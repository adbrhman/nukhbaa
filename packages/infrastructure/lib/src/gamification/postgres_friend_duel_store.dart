import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// A champion team as the lists read it: its id and its name.
typedef _ChampionTeam = ({FriendDuelTeamId id, String name});

/// Postgres adapter for [FriendDuelStore] (fdl12; migrations 0235 and 0236).
///
/// Every write that depends on the room's state is one transaction that
/// locks the room's row first ([lockSql]) and checks the state under that
/// lock. The database refusals the port lists arrive as constraint names and
/// become typed errors ([refusalOf]).
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2). The seats and the
/// round order are written and never read back.
final class PostgresFriendDuelStore implements FriendDuelStore {
  /// Creates the store over [_connection].
  const PostgresFriendDuelStore(this._connection);

  final PostgresConnection _connection;

  // NKtmd07
  /// The room in [row], or null when it cannot be read; for the team store,
  /// which locks and returns rooms with [lockSql] and [statusSql].
  static FriendDuel? duelOf(Map<String, dynamic> row) => _duel(row);

  static const String _columns = '''
d.id::text AS id, d.group_id::text AS group_id,
d.creator_id::text AS creator_id, d.name, d.size::integer AS size, d.status,
d.approved_by::text AS approved_by, d.approved_at, d.suspended_at,
d.deleted_at, d.created_at, d.mode, d.team_size::integer AS team_size''';

  /// One room.
  static const String findSql =
      '''
SELECT $_columns
FROM gamification.friend_duels d
WHERE d.id = @id::uuid
''';

  /// One room, its row locked until the transaction ends.
  static const String lockSql =
      '''
SELECT $_columns
FROM gamification.friend_duels d
WHERE d.id = @id::uuid
FOR UPDATE
''';

  /// A new room; the status is the column's default, `gathering`. The mode
  /// and the team size are 0242's.
  static const String insertSql = '''
INSERT INTO gamification.friend_duels
  (id, group_id, creator_id, name, size, created_at, mode, team_size)
VALUES (@id::uuid, @group_id::uuid, @creator_id::uuid, @name::text,
        @size::smallint, @at::timestamptz, @mode::text, @team_size::smallint)
''';

  /// One player of a room, with no seat yet.
  static const String joinSql = '''
INSERT INTO gamification.friend_duel_members (duel_id, user_id, joined_at)
VALUES (@id::uuid, @user_id::uuid, @at::timestamptz)
''';

  /// Takes one player out; no row comes back when he was not in the room.
  static const String leaveSql = '''
DELETE FROM gamification.friend_duel_members
WHERE duel_id = @id::uuid AND user_id = @user_id::uuid
RETURNING user_id::text AS user_id
''';

  /// One line of the room's log.
  static const String logSql = '''
INSERT INTO gamification.friend_duel_actions
  (duel_id, action, actor_id, occurred_at)
VALUES (@id::uuid, @action::text, @user_id::uuid, @at::timestamptz)
''';

  /// The number of players of a room.
  static const String countSql = '''
SELECT count(*)::integer AS member_count
FROM gamification.friend_duel_members
WHERE duel_id = @id::uuid
''';

  /// The players of a room, the creator first, then in joining order.
  static const String playersSql = '''
SELECT m.user_id::text AS user_id
FROM gamification.friend_duel_members m
JOIN gamification.friend_duels d ON d.id = m.duel_id
WHERE m.duel_id = @id::uuid
ORDER BY (m.user_id = d.creator_id) DESC, m.joined_at, m.user_id
''';

  /// The stored champion of one room (0240); null while it has none.
  static const String championSql = '''
SELECT d.champion_id::text AS champion_id
FROM gamification.friend_duels d
WHERE d.id = @id::uuid
''';

  /// Moves a room to another status.
  static const String statusSql =
      '''
UPDATE gamification.friend_duels AS d
SET status = @status::text
WHERE d.id = @id::uuid
RETURNING $_columns
''';

  /// The drawn seat of one player.
  static const String slotSql = '''
UPDATE gamification.friend_duel_members
SET slot = @slot::smallint
WHERE duel_id = @id::uuid AND user_id = @user_id::uuid
''';

  /// The approval: round order, status and approver in one update.
  static const String approveSql =
      '''
UPDATE gamification.friend_duels AS d
SET turns = string_to_array(@turns::text, ',')::smallint[],
    status = 'running',
    approved_by = @user_id::uuid,
    approved_at = @at::timestamptz
WHERE d.id = @id::uuid
RETURNING $_columns
''';

  /// Marks a room suspended.
  static const String suspendSql =
      '''
UPDATE gamification.friend_duels AS d
SET suspended_at = @at::timestamptz
WHERE d.id = @id::uuid
RETURNING $_columns
''';

  /// Clears the suspension.
  static const String resumeSql =
      '''
UPDATE gamification.friend_duels AS d
SET suspended_at = NULL
WHERE d.id = @id::uuid
RETURNING $_columns
''';

  /// Marks a room deleted; its rows stay.
  static const String deleteSql =
      '''
UPDATE gamification.friend_duels AS d
SET deleted_at = @at::timestamptz
WHERE d.id = @id::uuid
RETURNING $_columns
''';

  /// Finishes a room: status and champion in one update (0240).
  static const String finishSql =
      '''
UPDATE gamification.friend_duels AS d
SET status = 'finished', champion_id = @user_id::uuid
WHERE d.id = @id::uuid
RETURNING $_columns
''';

  /// Finishes a team room: status and champion team in one update (0242).
  static const String finishTeamSql =
      '''
UPDATE gamification.friend_duels AS d
SET status = 'finished', champion_team_id = @team_id::uuid
WHERE d.id = @id::uuid
RETURNING $_columns
''';

  /// The rooms that may move on.
  static const String advanceSql =
      '''
SELECT $_columns
FROM gamification.friend_duels d
WHERE d.status IN ('running', 'final')
  AND d.suspended_at IS NULL
  AND d.deleted_at IS NULL
ORDER BY d.approved_at, d.id
''';

  /// Every room with its group's name and its number of players, and the
  /// name of its champion team (0242) in the same read.
  static const String listAllSql =
      '''
SELECT $_columns, d.champion_id::text AS champion_id,
       d.champion_team_id::text AS champion_team_id,
       ct.name AS champion_team_name,
       g.name AS group_name,
       (SELECT count(*) FROM gamification.friend_duel_members m
        WHERE m.duel_id = d.id)::integer AS member_count
FROM gamification.friend_duels d
JOIN "group".groups g ON g.id = d.group_id
LEFT JOIN gamification.friend_duel_teams ct
  ON ct.id = d.champion_team_id AND ct.duel_id = d.id
ORDER BY d.created_at DESC, d.id DESC
''';

  /// The rooms of one group, with the count and the reader's seat, and the
  /// name of the champion team (0242), in one query.
  static const String listByGroupSql =
      '''
SELECT $_columns, d.champion_id::text AS champion_id,
       d.champion_team_id::text AS champion_team_id,
       ct.name AS champion_team_name,
       count(m.user_id)::integer AS member_count,
       COALESCE(bool_or(m.user_id = @user_id::uuid), FALSE) AS viewer_seated
FROM gamification.friend_duels d
LEFT JOIN gamification.friend_duel_members m ON m.duel_id = d.id
LEFT JOIN gamification.friend_duel_teams ct
  ON ct.id = d.champion_team_id AND ct.duel_id = d.id
WHERE d.group_id = @group_id::uuid
GROUP BY d.id, ct.id
ORDER BY d.created_at DESC, d.id DESC
''';

  /// The typed error of a database refusal named [constraint], or null when
  /// the port names none for it.
  static AppError? refusalOf(String? constraint) => switch (constraint) {
    'friend_duels_one_open_per_creator' => const AppError.invariant(
      'friend_duel.creator_has_open_room',
      'The creator already has an unfinished room',
    ),
    'friend_duels_creator_in_group' ||
    'friend_duel_members_in_group' => const AppError.authorization(
      'friend_duel.not_group_member',
      "The player is not a member of the room's group",
    ),
    'friend_duel_members_while_gathering' => const AppError.invariant(
      'friend_duel.not_gathering',
      'The room is not gathering players',
    ),
    'friend_duel_members_room_full' => const AppError.invariant(
      'friend_duel.room_full',
      'The room is full',
    ),
    'friend_duel_members_pkey' => const AppError.invariant(
      'friend_duel.already_member',
      'The player is already in the room',
    ),
    'friend_duels_champion_is_player' => const AppError.invariant(
      'friend_duel.champion_not_player',
      'The champion is not a player of the room',
    ),
    _ => null,
  };

  @override
  Future<Result<void>> createWithCreator(FriendDuel duel) async {
    final result = await _connection.runInTransaction<void>((tx) async {
      final at = duel.createdAt.toUtc();
      var error = await _write(tx, insertSql, {
        'id': duel.id.value,
        'group_id': duel.groupId.value,
        'creator_id': duel.creatorId.value,
        'name': duel.name,
        'size': duel.size,
        'at': at,
        'mode': duel.mode.wireValue,
        'team_size': duel.teamSize,
      });
      // A player of a team room joins a team (0242), so its organizer takes
      // a seat when he opens his team, not here.
      if (duel.mode == FriendDuelMode.individual) {
        error ??= await _write(tx, joinSql, {
          'id': duel.id.value,
          'user_id': duel.creatorId.value,
          'at': at,
        });
      }
      error ??= await _log(tx, duel.id, 'created', duel.creatorId, at);
      return error == null ? const Result.ok(null) : Result.err(error);
    });
    return switch (result) {
      Ok<void>() => const Result.ok(null),
      Err<void>(:final error) => Result.err(_typed(error)),
    };
  }

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) =>
      _read(_connection, findSql, {'id': id.value});

  @override
  Future<Result<FriendDuel>> addPlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) => _onLocked(duelId, (tx, duel) async {
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.status != FriendDuelStatus.gathering) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_gathering',
          'The room is not gathering players',
        ),
      );
    }
    var error = await _write(tx, joinSql, {
      'id': duelId.value,
      'user_id': userId.value,
      'at': at.toUtc(),
    });
    error ??= await _log(tx, duelId, 'joined', userId, at);
    if (error != null) {
      return Result.err(error);
    }
    final counted = await tx.query(countSql, parameters: {'id': duelId.value});
    if (counted is Err<List<Map<String, dynamic>>>) {
      return Result.err(counted.error);
    }
    final rows = (counted as Ok<List<Map<String, dynamic>>>).value;
    final count = rows.isEmpty ? null : _int(rows.first['member_count']);
    if (count == null) {
      return const Result.err(_corrupt);
    }
    if (count < duel.size) {
      return Result.ok(duel);
    }
    final full = await _returning(tx, statusSql, {
      'id': duelId.value,
      'status': FriendDuelStatus.awaitingApproval.wireValue,
    });
    if (full is Err<FriendDuel>) {
      return full;
    }
    final logged = await _log(tx, duelId, 'filled', userId, at);
    return logged == null ? full : Result.err(logged);
  });

  @override
  Future<Result<FriendDuel>> removePlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) => _onLocked(duelId, (tx, duel) async {
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (!_beforeApproval(duel)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_leavable',
          'The room can no longer be left',
        ),
      );
    }
    final removed = await tx.query(
      leaveSql,
      parameters: {'id': duelId.value, 'user_id': userId.value},
    );
    if (removed is Err<List<Map<String, dynamic>>>) {
      return Result.err(removed.error);
    }
    if ((removed as Ok<List<Map<String, dynamic>>>).value.isEmpty) {
      return const Result.err(
        AppError.authorization(
          'friend_duel.not_member',
          'The user is not a player of the room',
        ),
      );
    }
    var room = duel;
    if (duel.status == FriendDuelStatus.awaitingApproval) {
      final reopened = await _returning(tx, statusSql, {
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
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) =>
      _players(_connection, id);

  @override
  Future<Result<UserId?>> championOf(FriendDuelId id) async {
    final result = await _connection.query(
      championSql,
      parameters: {'id': id.value},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    return rows.isEmpty
        ? const Result<UserId?>.ok(null)
        : _champion(rows.first);
  }

  @override
  Future<Result<FriendDuel>> cancel({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) => _onLocked(duelId, (tx, duel) async {
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (!_beforeApproval(duel)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_cancellable',
          'The room can no longer be cancelled',
        ),
      );
    }
    return _moveTo(tx, duelId, FriendDuelStatus.cancelled, userId, at);
  });

  @override
  Future<Result<FriendDuel>> approve({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
    required List<H2hDrawSeat> seats,
    required List<int> turns,
  }) => _onLocked(duelId, (tx, duel) async {
    final refused = _notReviewable(duel);
    if (refused != null) {
      return Result.err(refused);
    }
    final read = await _players(tx, duelId);
    if (read is Err<List<UserId>>) {
      return Result.err(read.error);
    }
    final players = (read as Ok<List<UserId>>).value;
    final drawn = {for (final seat in seats) seat.userId.value};
    if (seats.length != players.length ||
        drawn.length != seats.length ||
        !drawn.containsAll([for (final p in players) p.value])) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.players_changed',
          'The players changed since the draw; approve again',
        ),
      );
    }
    for (final seat in seats) {
      final error = await _write(tx, slotSql, {
        'id': duelId.value,
        'user_id': seat.userId.value,
        'slot': seat.slot,
      });
      if (error != null) {
        return Result.err(error);
      }
    }
    final approved = await _returning(tx, approveSql, {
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

  @override
  Future<Result<FriendDuel>> reject({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _onLocked(duelId, (tx, duel) async {
    final refused = _notReviewable(duel);
    if (refused != null) {
      return Result.err(refused);
    }
    return _moveTo(tx, duelId, FriendDuelStatus.rejected, by, at);
  });

  @override
  Future<Result<FriendDuel>> suspend({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _onLocked(duelId, (tx, duel) async {
    if (duel.isDeleted) {
      return const Result.err(_deleted);
    }
    if (duel.isSuspended) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.already_suspended',
          'The room is already suspended',
        ),
      );
    }
    if (!duel.status.isOpen) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_open',
          'Only an unfinished room can be suspended',
        ),
      );
    }
    return _mark(
      tx,
      suspendSql,
      {'id': duelId.value, 'at': at.toUtc()},
      action: 'suspended',
      duelId: duelId,
      by: by,
      at: at,
    );
  });

  @override
  Future<Result<FriendDuel>> resume({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _onLocked(duelId, (tx, duel) async {
    if (duel.isDeleted) {
      return const Result.err(_deleted);
    }
    if (!duel.isSuspended) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_suspended',
          'The room is not suspended',
        ),
      );
    }
    return _mark(
      tx,
      resumeSql,
      {'id': duelId.value},
      action: 'resumed',
      duelId: duelId,
      by: by,
      at: at,
    );
  });

  @override
  Future<Result<FriendDuel>> delete({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _onLocked(duelId, (tx, duel) async {
    if (duel.isDeleted) {
      return const Result.err(_deleted);
    }
    return _mark(
      tx,
      deleteSql,
      {'id': duelId.value, 'at': at.toUtc()},
      action: 'deleted',
      duelId: duelId,
      by: by,
      at: at,
    );
  });

  @override
  Future<Result<List<FriendDuel>>> listToAdvance() async {
    final result = await _connection.query(advanceSql);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rooms = <FriendDuel>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final duel = _duel(row);
      if (duel == null) {
        return const Result.err(_corrupt);
      }
      rooms.add(duel);
    }
    return Result.ok(rooms);
  }

  @override
  Future<Result<FriendDuel>> startFinal({required FriendDuelId duelId}) =>
      _onLocked(duelId, (tx, duel) async {
        final closed = _closed(duel);
        if (closed != null) {
          return Result.err(closed);
        }
        if (duel.status != FriendDuelStatus.running) {
          return const Result.err(
            AppError.invariant(
              'friend_duel.not_running',
              'The room is not running',
            ),
          );
        }
        return _returning(tx, statusSql, {
          'id': duelId.value,
          'status': FriendDuelStatus.finalMatch.wireValue,
        });
      });

  @override
  Future<Result<FriendDuel>> finish({
    required FriendDuelId duelId,
    required UserId champion,
  }) => _onLocked(duelId, (tx, duel) async {
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.status != FriendDuelStatus.finalMatch) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_in_final',
          'The room is not in its final',
        ),
      );
    }
    return _returning(tx, finishSql, {
      'id': duelId.value,
      'user_id': champion.value,
    });
  });

  @override
  Future<Result<List<FriendDuelOverview>>> listAll() async {
    final result = await _connection.query(listAllSql);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rooms = <FriendDuelOverview>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final duel = _duel(row);
      final groupName = row['group_name'];
      final count = _int(row['member_count']);
      final champion = _champion(row);
      final championTeam = _championTeam(row);
      if (duel == null ||
          groupName is! String ||
          count == null ||
          champion is Err<UserId?> ||
          championTeam is Err<_ChampionTeam?>) {
        return const Result.err(_corrupt);
      }
      final team = (championTeam as Ok<_ChampionTeam?>).value;
      rooms.add(
        FriendDuelOverview(
          duel: duel,
          groupName: groupName,
          memberCount: count,
          championId: (champion as Ok<UserId?>).value,
          championTeamId: team?.id,
          championTeamName: team?.name,
        ),
      );
    }
    return Result.ok(rooms);
  }

  @override
  Future<Result<List<FriendDuelListing>>> listByGroup({
    required GroupId groupId,
    required UserId viewer,
  }) async {
    final result = await _connection.query(
      listByGroupSql,
      parameters: {'group_id': groupId.value, 'user_id': viewer.value},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rooms = <FriendDuelListing>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final duel = _duel(row);
      final count = _int(row['member_count']);
      final seated = row['viewer_seated'];
      final winner = _champion(row);
      final championTeam = _championTeam(row);
      if (duel == null ||
          count == null ||
          seated is! bool ||
          winner is Err<UserId?> ||
          championTeam is Err<_ChampionTeam?>) {
        return const Result.err(_corrupt);
      }
      final team = (championTeam as Ok<_ChampionTeam?>).value;
      rooms.add(
        FriendDuelListing(
          duel: duel,
          memberCount: count,
          viewerSeated: seated,
          championId: (winner as Ok<UserId?>).value,
          championTeamId: team?.id,
          championTeamName: team?.name,
        ),
      );
    }
    return Result.ok(rooms);
  }

  /// Locks the room's row, then runs [write] on the room as read under the
  /// lock. An [Err] rolls the whole transaction back.
  Future<Result<FriendDuel>> _onLocked(
    FriendDuelId id,
    Future<Result<FriendDuel>> Function(DbExecutor tx, FriendDuel duel) write,
  ) async {
    final result = await _connection.runInTransaction<FriendDuel>((tx) async {
      final locked = await _read(tx, lockSql, {'id': id.value});
      if (locked is Err<FriendDuel?>) {
        return Result.err(locked.error);
      }
      final duel = (locked as Ok<FriendDuel?>).value;
      if (duel == null) {
        return const Result.err(_notFound);
      }
      return write(tx, duel);
    });
    return switch (result) {
      Ok<FriendDuel>() => result,
      Err<FriendDuel>(:final error) => Result.err(_typed(error)),
    };
  }

  /// Moves the locked room to [status] and logs it under the same word.
  Future<Result<FriendDuel>> _moveTo(
    DbExecutor tx,
    FriendDuelId duelId,
    FriendDuelStatus status,
    UserId by,
    DateTime at,
  ) => _mark(
    tx,
    statusSql,
    {'id': duelId.value, 'status': status.wireValue},
    action: status.wireValue,
    duelId: duelId,
    by: by,
    at: at,
  );

  /// Runs one update of the locked room, then writes its log line.
  Future<Result<FriendDuel>> _mark(
    DbExecutor tx,
    String sql,
    Map<String, Object?> parameters, {
    required String action,
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) async {
    final updated = await _returning(tx, sql, parameters);
    if (updated is Err<FriendDuel>) {
      return updated;
    }
    final logged = await _log(tx, duelId, action, by, at);
    return logged == null ? updated : Result.err(logged);
  }

  Future<AppError?> _log(
    DbExecutor tx,
    FriendDuelId duelId,
    String action,
    UserId actor,
    DateTime at,
  ) => _write(tx, logSql, {
    'id': duelId.value,
    'action': action,
    'user_id': actor.value,
    'at': at.toUtc(),
  });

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

  static Future<Result<FriendDuel?>> _read(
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
      return const Result.ok(null);
    }
    final duel = _duel(rows.first);
    return duel == null ? const Result.err(_corrupt) : Result.ok(duel);
  }

  static Future<Result<FriendDuel>> _returning(
    DbExecutor db,
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final read = await _read(db, sql, parameters);
    if (read is Err<FriendDuel?>) {
      return Result.err(read.error);
    }
    final duel = (read as Ok<FriendDuel?>).value;
    return duel == null ? const Result.err(_notFound) : Result.ok(duel);
  }

  static Future<Result<List<UserId>>> _players(
    DbExecutor db,
    FriendDuelId id,
  ) async {
    final result = await db.query(playersSql, parameters: {'id': id.value});
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final players = <UserId>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      if (user is Err<UserId>) {
        return const Result.err(_corrupt);
      }
      players.add((user as Ok<UserId>).value);
    }
    return Result.ok(players);
  }

  /// The champion in [row]: null when the room has none; an error when the
  /// stored value is not a user id.
  static Result<UserId?> _champion(Map<String, dynamic> row) {
    final raw = row['champion_id'];
    if (raw == null) {
      return const Result.ok(null);
    }
    final user = UserId.tryParse(raw.toString());
    return user is Err<UserId>
        ? const Result.err(_corrupt)
        : Result.ok((user as Ok<UserId>).value);
  }

  // NKtmd09d5
  /// The champion team in [row]: null when the room has none; an error when
  /// the stored id is not a team id or the read brought no name with it.
  static Result<_ChampionTeam?> _championTeam(Map<String, dynamic> row) {
    final raw = row['champion_team_id'];
    if (raw == null) {
      return const Result.ok(null);
    }
    final id = FriendDuelTeamId.tryParse(raw.toString());
    final name = row['champion_team_name'];
    if (id is Err<FriendDuelTeamId> || name is! String) {
      return const Result.err(_corrupt);
    }
    return Result.ok((id: (id as Ok<FriendDuelTeamId>).value, name: name));
  }

  /// A room that is gone or suspended takes no player action.
  static AppError? _closed(FriendDuel duel) {
    if (duel.isDeleted) {
      return _notFound;
    }
    if (duel.isSuspended) {
      return const AppError.invariant(
        'friend_duel.suspended',
        'The room is suspended',
      );
    }
    return null;
  }

  static bool _beforeApproval(FriendDuel duel) =>
      duel.status == FriendDuelStatus.gathering ||
      duel.status == FriendDuelStatus.awaitingApproval;

  static AppError? _notReviewable(FriendDuel duel) {
    final closed = _closed(duel);
    if (closed != null) {
      return closed;
    }
    if (duel.status != FriendDuelStatus.awaitingApproval) {
      return const AppError.invariant(
        'friend_duel.not_awaiting_approval',
        'The room is not awaiting approval',
      );
    }
    return null;
  }

  static AppError _typed(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return refusalOf(cause.constraintName) ?? error;
  }

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _deleted = AppError.invariant(
    'friend_duel.deleted',
    'The room was deleted',
  );

  static const AppError _corrupt = AppError.transient(
    'friend_duel.row_corrupt',
    'A stored friend duel row could not be read',
  );

  static FriendDuel? _duel(Map<String, dynamic> row) {
    final id = FriendDuelId.tryParse(row['id']?.toString());
    final group = GroupId.tryParse(row['group_id']?.toString());
    final creator = UserId.tryParse(row['creator_id']?.toString());
    final status = FriendDuelStatus.tryParse(row['status']?.toString());
    final name = row['name'];
    final size = _int(row['size']);
    final createdAt = _time(row['created_at']);
    final mode = FriendDuelMode.tryParse(row['mode']?.toString());
    final teamSize = _int(row['team_size']);
    // Only a team room has a team size, and a sound one.
    final sized =
        mode is Ok<FriendDuelMode> && mode.value == FriendDuelMode.teams
        ? teamSize != null && FriendDuelTeamPolicy.isValidTeamSize(teamSize)
        : teamSize == null;
    if (mode is Err<FriendDuelMode> ||
        !sized ||
        id is Err<FriendDuelId> ||
        group is Err<GroupId> ||
        creator is Err<UserId> ||
        status is Err<FriendDuelStatus> ||
        name is! String ||
        size == null ||
        createdAt == null) {
      return null;
    }
    final approver = row['approved_by'];
    final approvedBy = approver == null
        ? null
        : UserId.tryParse(approver.toString());
    if (approvedBy is Err<UserId>) {
      return null;
    }
    return FriendDuel.fromStored(
      id: (id as Ok<FriendDuelId>).value,
      groupId: (group as Ok<GroupId>).value,
      creatorId: (creator as Ok<UserId>).value,
      name: name,
      size: size,
      status: (status as Ok<FriendDuelStatus>).value,
      approvedBy: (approvedBy as Ok<UserId>?)?.value,
      approvedAt: _time(row['approved_at']),
      suspendedAt: _time(row['suspended_at']),
      deletedAt: _time(row['deleted_at']),
      createdAt: createdAt,
      mode: (mode as Ok<FriendDuelMode>).value,
      teamSize: teamSize,
    );
  }

  static int? _int(Object? raw) {
    if (raw is int) {
      return raw;
    }
    if (raw is BigInt && raw.isValidInt) {
      return raw.toInt();
    }
    return null;
  }

  static DateTime? _time(Object? raw) => raw is DateTime ? raw.toUtc() : null;
}
