import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_store.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

// NKtmd07
/// Postgres adapter for [FriendDuelTeamStore] (tmd07; migration 0242).
///
/// Every write is one transaction that locks the room's row first
/// ([PostgresFriendDuelStore.lockSql]) and checks the room, its teams and
/// its seats under that lock. The database refusals arrive as constraint
/// names and become typed errors ([refusalOf]).
///
/// Never throws; binds every value through a `@named` parameter. The seats
/// of the teams and the round order are written and never returned by the
/// writes.
final class PostgresFriendDuelTeamStore
    implements FriendDuelTeamStore, FriendDuelStartStore {
  /// Creates the store over [_connection].
  const PostgresFriendDuelTeamStore(this._connection);

  final PostgresConnection _connection;

  /// The teams of one room, oldest first.
  static const String teamsSql = '''
SELECT t.id::text AS id, t.duel_id::text AS duel_id,
       t.leader_id::text AS leader_id, t.name, t.slot::integer AS slot,
       t.created_at
FROM gamification.friend_duel_teams t
WHERE t.duel_id = @id::uuid
ORDER BY t.created_at, t.id
''';

  /// The stored champion team of one room (0242); null while it has none.
  static const String championTeamSql = '''
SELECT d.champion_team_id::text AS champion_team_id
FROM gamification.friend_duels d
WHERE d.id = @id::uuid
''';

  /// Every player of one room who is in a team.
  static const String rostersSql = '''
SELECT m.team_id::text AS team_id, m.user_id::text AS user_id
FROM gamification.friend_duel_members m
WHERE m.duel_id = @id::uuid AND m.team_id IS NOT NULL
ORDER BY m.joined_at, m.user_id
''';

  /// A new team, with no seat yet.
  static const String insertTeamSql = '''
INSERT INTO gamification.friend_duel_teams
  (id, duel_id, leader_id, name, created_at)
VALUES (@team_id::uuid, @id::uuid, @user_id::uuid, @name::text,
        @at::timestamptz)
''';

  /// One player of a team.
  static const String joinSql = '''
INSERT INTO gamification.friend_duel_members
  (duel_id, user_id, team_id, joined_at)
VALUES (@id::uuid, @user_id::uuid, @team_id::uuid, @at::timestamptz)
''';

  /// Takes one player out of a team; no row comes back when he was not in it.
  static const String leaveSql = '''
DELETE FROM gamification.friend_duel_members
WHERE duel_id = @id::uuid AND user_id = @user_id::uuid
  AND team_id = @team_id::uuid
RETURNING user_id::text AS user_id
''';

  /// The drawn seat of one team.
  static const String slotSql = '''
UPDATE gamification.friend_duel_teams
SET slot = @slot::smallint
WHERE duel_id = @id::uuid AND id = @team_id::uuid
''';

  /// The typed error of a database refusal named [constraint], or null when
  /// none is named for it.
  static AppError? refusalOf(String? constraint) => switch (constraint) {
    'friend_duel_teams_name_uniq' => const AppError.invariant(
      'friend_duel.team_name_taken',
      'Another team of the room has this name',
    ),
    'friend_duel_teams_leader_uniq' => const AppError.invariant(
      'friend_duel.already_leads_team',
      'You already lead a team of the room',
    ),
    'friend_duel_teams_room_full' => _teamsFull,
    'friend_duel_teams_while_gathering' => _notGathering,
    'friend_duel_teams_in_team_room' => _notTeamRoom,
    'friend_duel_teams_leader_in_group' => const AppError.authorization(
      'friend_duel.not_group_member',
      "The player is not a member of the room's group",
    ),
    'friend_duel_members_team_full' => _teamFull,
    'friend_duels_teams_full_to_advance' => const AppError.invariant(
      'friend_duel.not_full',
      'Every team must be full',
    ),
    'friend_duels_creator_leads_team' => _organizerReserved,
    'friend_duels_champion_is_team' => const AppError.invariant(
      'friend_duel.champion_not_team',
      'The champion is not a team of the room',
    ),
    _ => PostgresFriendDuelStore.refusalOf(constraint),
  };

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) =>
      _teams(_connection, duelId);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) => _rosters(_connection, duelId);

  // NKtmd09d3
  @override
  Future<Result<FriendDuelTeamId?>> championTeamOf(FriendDuelId duelId) async {
    final result = await _connection.query(
      championTeamSql,
      parameters: {'id': duelId.value},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    final raw = rows.isEmpty ? null : rows.first['champion_team_id'];
    if (raw == null) {
      return const Result<FriendDuelTeamId?>.ok(null);
    }
    final team = FriendDuelTeamId.tryParse(raw.toString());
    return team is Err<FriendDuelTeamId>
        ? const Result.err(_corrupt)
        : Result.ok((team as Ok<FriendDuelTeamId>).value);
  }

  @override
  Future<Result<void>> openTeam(FriendDuelTeam team) =>
      _onLocked<void>(team.duelId, (tx, duel) async {
        final refused = _closed(duel) ?? _notOpen(duel);
        if (refused != null) {
          return Result.err(refused);
        }
        final read = await _teams(tx, duel.id);
        if (read is Err<List<FriendDuelTeam>>) {
          return Result.err(read.error);
        }
        final teams = (read as Ok<List<FriendDuelTeam>>).value;
        if (teams.any((t) => t.leaderId == team.leaderId)) {
          return const Result.err(
            AppError.invariant(
              'friend_duel.already_leads_team',
              'You already lead a team of the room',
            ),
          );
        }
        final wanted = duel.teamCount ?? 0;
        if (teams.length >= wanted) {
          return const Result.err(_teamsFull);
        }
        final organizerWaits =
            team.leaderId != duel.creatorId &&
            !teams.any((t) => t.leaderId == duel.creatorId);
        if (organizerWaits && teams.length >= wanted - 1) {
          return const Result.err(_organizerReserved);
        }
        final at = team.createdAt.toUtc();
        var error = await _write(tx, insertTeamSql, {
          'team_id': team.id.value,
          'id': duel.id.value,
          'user_id': team.leaderId.value,
          'name': team.name,
          'at': at,
        });
        error ??= await _write(tx, joinSql, {
          'id': duel.id.value,
          'user_id': team.leaderId.value,
          'team_id': team.id.value,
          'at': at,
        });
        error ??= await _log(tx, duel.id, 'joined', team.leaderId, at);
        return error == null ? const Result.ok(null) : Result.err(error);
      });

  @override
  Future<Result<FriendDuel>> addTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  }) => _onLocked<FriendDuel>(duelId, (tx, duel) async {
    final refused = _closed(duel) ?? _notOpen(duel);
    if (refused != null) {
      return Result.err(refused);
    }
    final team = await _team(tx, duelId, teamId);
    if (team is Err<FriendDuelTeam>) {
      return Result.err(team.error);
    }
    final read = await _rosters(tx, duelId);
    if (read is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return Result.err(read.error);
    }
    final rosters = (read as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    if ((rosters[teamId]?.length ?? 0) >= (duel.teamSize ?? 0)) {
      return const Result.err(_teamFull);
    }
    var error = await _write(tx, joinSql, {
      'id': duelId.value,
      'user_id': userId.value,
      'team_id': teamId.value,
      'at': at.toUtc(),
    });
    error ??= await _log(tx, duelId, 'joined', userId, at);
    // NKtlg10d2: a full team room gathers until its organizer starts it.
    return error == null ? Result.ok(duel) : Result.err(error);
  });

  @override
  Future<Result<FriendDuel>> startTeamRoom({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _onLocked<FriendDuel>(duelId, (tx, duel) async {
    final refused = _closed(duel) ?? _notOpen(duel);
    if (refused != null) {
      return Result.err(refused);
    }
    final teams = await _teams(tx, duelId);
    if (teams is Err<List<FriendDuelTeam>>) {
      return Result.err(teams.error);
    }
    final read = await _rosters(tx, duelId);
    if (read is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return Result.err(read.error);
    }
    final rosters = (read as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    final full = (teams as Ok<List<FriendDuelTeam>>).value.where((team) {
      final players = rosters[team.id] ?? const <UserId>[];
      return players.length == duel.teamSize && players.contains(team.leaderId);
    });
    if (full.length != duel.teamCount) {
      return const Result.err(_notFull);
    }
    final started = await _returning(tx, PostgresFriendDuelStore.statusSql, {
      'id': duelId.value,
      'status': FriendDuelStatus.awaitingApproval.wireValue,
    });
    if (started is Err<FriendDuel>) {
      return started;
    }
    final logged = await _log(tx, duelId, 'filled', by, at);
    return logged == null ? started : Result.err(logged);
  });

  @override
  Future<Result<FriendDuel>> removeTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  }) => _onLocked<FriendDuel>(duelId, (tx, duel) async {
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.mode != FriendDuelMode.teams) {
      return const Result.err(_notTeamRoom);
    }
    if (duel.status != FriendDuelStatus.gathering &&
        duel.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_leavable',
          'The room can no longer be left',
        ),
      );
    }
    final team = await _team(tx, duelId, teamId);
    if (team is Err<FriendDuelTeam>) {
      return Result.err(team.error);
    }
    if ((team as Ok<FriendDuelTeam>).value.leaderId == userId) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.leader_cannot_leave',
          'The leader stays in the team',
        ),
      );
    }
    final removed = await tx.query(
      leaveSql,
      parameters: {
        'id': duelId.value,
        'user_id': userId.value,
        'team_id': teamId.value,
      },
    );
    if (removed is Err<List<Map<String, dynamic>>>) {
      return Result.err(removed.error);
    }
    if ((removed as Ok<List<Map<String, dynamic>>>).value.isEmpty) {
      return const Result.err(
        AppError.authorization(
          'friend_duel.not_member',
          'The user is not a player of the team',
        ),
      );
    }
    var room = duel;
    if (duel.status == FriendDuelStatus.awaitingApproval) {
      final reopened = await _returning(tx, PostgresFriendDuelStore.statusSql, {
        'id': duelId.value,
        'status': FriendDuelStatus.gathering.wireValue,
      });
      if (reopened is Err<FriendDuel>) {
        return reopened;
      }
      room = (reopened as Ok<FriendDuel>).value;
    }
    final logged = await _log(tx, duelId, 'left', userId, at);
    return logged == null ? Result.ok(room) : Result.err(logged);
  });

  @override
  Future<Result<FriendDuel>> approveTeamRoom({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
    required List<FriendDuelTeamSeat> seats,
    required List<int> turns,
  }) => _onLocked<FriendDuel>(duelId, (tx, duel) async {
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_awaiting_approval',
          'The room is not awaiting approval',
        ),
      );
    }
    if (duel.mode != FriendDuelMode.teams) {
      return const Result.err(_notTeamRoom);
    }
    final read = await _teams(tx, duelId);
    if (read is Err<List<FriendDuelTeam>>) {
      return Result.err(read.error);
    }
    final teams = (read as Ok<List<FriendDuelTeam>>).value;
    final drawn = {for (final seat in seats) seat.teamId.value};
    if (seats.length != teams.length ||
        drawn.length != seats.length ||
        !drawn.containsAll([for (final t in teams) t.id.value])) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.players_changed',
          'The teams changed since the draw; approve again',
        ),
      );
    }
    for (final seat in seats) {
      final error = await _write(tx, slotSql, {
        'id': duelId.value,
        'team_id': seat.teamId.value,
        'slot': seat.slot,
      });
      if (error != null) {
        return Result.err(error);
      }
    }
    final approved = await _returning(tx, PostgresFriendDuelStore.approveSql, {
      'id': duelId.value,
      'turns': turns.join(','),
      'user_id': by.value,
      'at': at.toUtc(),
    });
    if (approved is Err<FriendDuel>) {
      return approved;
    }
    final logged = await _log(tx, duelId, 'approved', by, at);
    return logged == null ? approved : Result.err(logged);
  });

  // NKtmd08
  @override
  Future<Result<FriendDuel>> finishTeamRoom({
    required FriendDuelId duelId,
    required FriendDuelTeamId champion,
  }) => _onLocked<FriendDuel>(duelId, (tx, duel) async {
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.mode != FriendDuelMode.teams) {
      return const Result.err(_notTeamRoom);
    }
    if (duel.status != FriendDuelStatus.finalMatch) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_in_final',
          'The room is not in its final',
        ),
      );
    }
    final team = await _team(tx, duelId, champion);
    if (team is Err<FriendDuelTeam>) {
      return Result.err(team.error);
    }
    return _returning(tx, PostgresFriendDuelStore.finishTeamSql, {
      'id': duelId.value,
      'team_id': champion.value,
    });
  });

  /// Locks the room's row, then runs [write] on the room as read under the
  /// lock. An [Err] rolls the whole transaction back.
  Future<Result<T>> _onLocked<T>(
    FriendDuelId id,
    Future<Result<T>> Function(DbExecutor tx, FriendDuel duel) write,
  ) async {
    final result = await _connection.runInTransaction<T>((tx) async {
      final locked = await _returning(tx, PostgresFriendDuelStore.lockSql, {
        'id': id.value,
      });
      if (locked is Err<FriendDuel>) {
        return Result.err(locked.error);
      }
      return write(tx, (locked as Ok<FriendDuel>).value);
    });
    return switch (result) {
      Ok<T>() => result,
      Err<T>(:final error) => Result.err(_typed(error)),
    };
  }

  static Future<Result<FriendDuel>> _returning(
    DbExecutor db,
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final result = await db.query(sql, parameters: parameters);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return const Result.err(
        AppError.invariant('friend_duel.not_found', 'There is no such room'),
      );
    }
    final duel = PostgresFriendDuelStore.duelOf(rows.first);
    return duel == null ? const Result.err(_corrupt) : Result.ok(duel);
  }

  static Future<Result<List<FriendDuelTeam>>> _teams(
    DbExecutor db,
    FriendDuelId id,
  ) async {
    final result = await db.query(teamsSql, parameters: {'id': id.value});
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final teams = <FriendDuelTeam>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final team = _teamRow(row);
      if (team == null) {
        return const Result.err(_corrupt);
      }
      teams.add(team);
    }
    return Result.ok(teams);
  }

  static Future<Result<FriendDuelTeam>> _team(
    DbExecutor db,
    FriendDuelId duelId,
    FriendDuelTeamId teamId,
  ) async {
    final read = await _teams(db, duelId);
    if (read is Err<List<FriendDuelTeam>>) {
      return Result.err(read.error);
    }
    for (final team in (read as Ok<List<FriendDuelTeam>>).value) {
      if (team.id == teamId) {
        return Result.ok(team);
      }
    }
    return const Result.err(
      AppError.invariant(
        'friend_duel.team_not_found',
        'There is no such team in the room',
      ),
    );
  }

  static Future<Result<Map<FriendDuelTeamId, List<UserId>>>> _rosters(
    DbExecutor db,
    FriendDuelId id,
  ) async {
    final result = await db.query(rostersSql, parameters: {'id': id.value});
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rosters = <FriendDuelTeamId, List<UserId>>{};
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final team = FriendDuelTeamId.tryParse(row['team_id']?.toString());
      final user = UserId.tryParse(row['user_id']?.toString());
      if (team is Err<FriendDuelTeamId> || user is Err<UserId>) {
        return const Result.err(_corrupt);
      }
      rosters
          .putIfAbsent((team as Ok<FriendDuelTeamId>).value, () => <UserId>[])
          .add((user as Ok<UserId>).value);
    }
    return Result.ok(rosters);
  }

  static FriendDuelTeam? _teamRow(Map<String, dynamic> row) {
    final id = FriendDuelTeamId.tryParse(row['id']?.toString());
    final duel = FriendDuelId.tryParse(row['duel_id']?.toString());
    final leader = UserId.tryParse(row['leader_id']?.toString());
    final name = row['name'];
    final slot = row['slot'];
    final createdAt = row['created_at'];
    if (id is Err<FriendDuelTeamId> ||
        duel is Err<FriendDuelId> ||
        leader is Err<UserId> ||
        name is! String ||
        (slot != null && slot is! int) ||
        createdAt is! DateTime) {
      return null;
    }
    return FriendDuelTeam.fromStored(
      id: (id as Ok<FriendDuelTeamId>).value,
      duelId: (duel as Ok<FriendDuelId>).value,
      leaderId: (leader as Ok<UserId>).value,
      name: name,
      slot: slot as int?,
      createdAt: createdAt.toUtc(),
    );
  }

  static Future<AppError?> _write(
    DbExecutor db,
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final result = await db.query(sql, parameters: parameters);
    return switch (result) {
      Ok<List<Map<String, dynamic>>>() => null,
      Err<List<Map<String, dynamic>>>(:final error) => error,
    };
  }

  static Future<AppError?> _log(
    DbExecutor tx,
    FriendDuelId duelId,
    String action,
    UserId actor,
    DateTime at,
  ) => _write(tx, PostgresFriendDuelStore.logSql, {
    'id': duelId.value,
    'action': action,
    'user_id': actor.value,
    'at': at.toUtc(),
  });

  /// A room that is gone or suspended takes no action.
  static AppError? _closed(FriendDuel duel) {
    if (duel.isDeleted) {
      return const AppError.invariant(
        'friend_duel.not_found',
        'There is no such room',
      );
    }
    if (duel.isSuspended) {
      return const AppError.invariant(
        'friend_duel.suspended',
        'The room is suspended',
      );
    }
    return null;
  }

  /// Why [duel] takes no new team or player, or null.
  static AppError? _notOpen(FriendDuel duel) {
    if (duel.mode != FriendDuelMode.teams) {
      return _notTeamRoom;
    }
    return duel.status == FriendDuelStatus.gathering ? null : _notGathering;
  }

  static AppError _typed(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return refusalOf(cause.constraintName) ?? error;
  }

  static const AppError _notGathering = AppError.invariant(
    'friend_duel.not_gathering',
    'The room is not gathering players',
  );

  static const AppError _notTeamRoom = AppError.invariant(
    'friend_duel.not_team_room',
    'The room has no teams',
  );

  static const AppError _teamsFull = AppError.invariant(
    'friend_duel.teams_full',
    'Every team of the room is opened',
  );

  static const AppError _teamFull = AppError.invariant(
    'friend_duel.team_full',
    'The team is full',
  );

  static const AppError _notFull = AppError.invariant(
    'friend_duel.not_full',
    'Every team must be full before the start',
  );

  static const AppError _organizerReserved = AppError.invariant(
    'friend_duel.organizer_team_reserved',
    "The last team is kept for the room's organizer",
  );

  static const AppError _corrupt = AppError.transient(
    'friend_duel.row_corrupt',
    'A stored friend duel row could not be read',
  );
}
