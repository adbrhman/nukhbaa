import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_store.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_team_store.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// One player who changes team, with the join time to keep.
typedef _Move = ({String player, String team, DateTime joinedAt});

// NKtlg10c3
/// Postgres adapter for [FriendDuelRosterStore] (tlg10c3).
///
/// One transaction that locks the room's row first and re-checks under that
/// lock. The database never changes a player's team (0242), so every moved
/// player is deleted and inserted again with the same join time; all leave
/// before any joins, so a swap between two full teams fits. A player joins
/// only a gathering room, so a room waiting for the owner is reopened and
/// closed again inside the same transaction. `at` is not written: the move
/// adds no action row and keeps the join time.
///
/// Never throws; binds every value through a `@named` parameter.
final class PostgresFriendDuelRosterStore implements FriendDuelRosterStore {
  /// Creates the store over [_connection].
  const PostgresFriendDuelRosterStore(this._connection);

  final PostgresConnection _connection;

  /// Every player of one room who is in a team, with the join time.
  static const String membersSql = '''
SELECT m.team_id::text AS team_id, m.user_id::text AS user_id, m.joined_at
FROM gamification.friend_duel_members m
WHERE m.duel_id = @id::uuid AND m.team_id IS NOT NULL
''';

  /// Takes one player out of the room.
  static const String leaveSql = '''
DELETE FROM gamification.friend_duel_members
WHERE duel_id = @id::uuid AND user_id = @user_id::uuid
''';

  @override
  Future<Result<FriendDuel>> placePlayers({
    required FriendDuelId duelId,
    required Map<UserId, FriendDuelTeamId> placements,
    required DateTime at,
  }) async {
    final result = await _connection.runInTransaction<FriendDuel>(
      (tx) => _place(tx, duelId, placements),
    );
    return switch (result) {
      Ok<FriendDuel>() => result,
      Err<FriendDuel>(:final error) => Result.err(_typed(error)),
    };
  }

  static Future<Result<FriendDuel>> _place(
    DbExecutor tx,
    FriendDuelId duelId,
    Map<UserId, FriendDuelTeamId> placements,
  ) async {
    final id = {'id': duelId.value};
    final locked = await _room(tx, PostgresFriendDuelStore.lockSql, id);
    if (locked is Err<FriendDuel>) {
      return locked;
    }
    final duel = (locked as Ok<FriendDuel>).value;
    final refused = _refusal(duel);
    if (refused != null) {
      return Result.err(refused);
    }

    final teams = await tx.query(
      PostgresFriendDuelTeamStore.teamsSql,
      parameters: id,
    );
    if (teams is Err<List<Map<String, dynamic>>>) {
      return Result.err(teams.error);
    }
    final members = await tx.query(membersSql, parameters: id);
    if (members is Err<List<Map<String, dynamic>>>) {
      return Result.err(members.error);
    }
    final teamIds = <String>{};
    final leaders = <String>{};
    for (final row in (teams as Ok<List<Map<String, dynamic>>>).value) {
      final team = row['id'];
      final leader = row['leader_id'];
      if (team is! String || leader is! String) {
        return const Result.err(_corrupt);
      }
      teamIds.add(team);
      leaders.add(leader);
    }
    final seats = <String, ({String team, DateTime joinedAt})>{};
    final counts = <String, int>{};
    for (final row in (members as Ok<List<Map<String, dynamic>>>).value) {
      final team = row['team_id'];
      final user = row['user_id'];
      final joinedAt = row['joined_at'];
      if (team is! String || user is! String || joinedAt is! DateTime) {
        return const Result.err(_corrupt);
      }
      seats[user] = (team: team, joinedAt: joinedAt);
      counts[team] = (counts[team] ?? 0) + 1;
    }

    final moves = <_Move>[];
    for (final MapEntry(:key, :value) in placements.entries) {
      final seat = seats[key.value];
      if (seat == null) {
        return const Result.err(
          AppError.authorization(
            'friend_duel.not_member',
            'The user is not a player of the room',
          ),
        );
      }
      if (leaders.contains(key.value)) {
        return const Result.err(
          AppError.invariant(
            'friend_duel.leader_cannot_leave',
            'The leader stays in the team',
          ),
        );
      }
      if (!teamIds.contains(value.value)) {
        return const Result.err(
          AppError.invariant(
            'friend_duel.team_not_found',
            'There is no such team in the room',
          ),
        );
      }
      if (seat.team != value.value) {
        moves.add((
          player: key.value,
          team: value.value,
          joinedAt: seat.joinedAt,
        ));
        counts[seat.team] = counts[seat.team]! - 1;
        counts[value.value] = (counts[value.value] ?? 0) + 1;
      }
    }
    if (moves.isEmpty) {
      return Result.ok(duel);
    }
    if (counts.values.any((count) => count > (duel.teamSize ?? 0))) {
      return const Result.err(
        AppError.invariant('friend_duel.team_full', 'The team is full'),
      );
    }

    final reviewed = duel.status == FriendDuelStatus.awaitingApproval;
    if (reviewed) {
      final reopened = await _status(tx, duelId, FriendDuelStatus.gathering);
      if (reopened is Err<FriendDuel>) {
        return reopened;
      }
    }
    for (final move in moves) {
      final left = await tx.query(
        leaveSql,
        parameters: {'id': duelId.value, 'user_id': move.player},
      );
      if (left is Err<List<Map<String, dynamic>>>) {
        return Result.err(left.error);
      }
    }
    for (final move in moves) {
      final joined = await tx.query(
        PostgresFriendDuelTeamStore.joinSql,
        parameters: {
          'id': duelId.value,
          'user_id': move.player,
          'team_id': move.team,
          'at': move.joinedAt.toUtc(),
        },
      );
      if (joined is Err<List<Map<String, dynamic>>>) {
        return Result.err(joined.error);
      }
    }
    return reviewed
        ? _status(tx, duelId, FriendDuelStatus.awaitingApproval)
        : Result.ok(duel);
  }

  static Future<Result<FriendDuel>> _status(
    DbExecutor tx,
    FriendDuelId duelId,
    FriendDuelStatus status,
  ) => _room(tx, PostgresFriendDuelStore.statusSql, {
    'id': duelId.value,
    'status': status.wireValue,
  });

  static Future<Result<FriendDuel>> _room(
    DbExecutor tx,
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final result = await tx.query(sql, parameters: parameters);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return const Result.err(_notFound);
    }
    final duel = PostgresFriendDuelStore.duelOf(rows.first);
    return duel == null ? const Result.err(_corrupt) : Result.ok(duel);
  }

  /// Why the players of [duel] cannot be moved, or null.
  static AppError? _refusal(FriendDuel duel) {
    if (duel.isDeleted) {
      return _notFound;
    }
    if (duel.isSuspended) {
      return const AppError.invariant(
        'friend_duel.suspended',
        'The room is suspended',
      );
    }
    if (duel.mode != FriendDuelMode.teams) {
      return const AppError.invariant(
        'friend_duel.not_team_room',
        'The room has no teams',
      );
    }
    if (duel.status != FriendDuelStatus.gathering &&
        duel.status != FriendDuelStatus.awaitingApproval) {
      return const AppError.invariant(
        'friend_duel.teams_locked',
        'The teams can no longer be changed',
      );
    }
    return null;
  }

  static AppError _typed(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return PostgresFriendDuelTeamStore.refusalOf(cause.constraintName) ?? error;
  }

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _corrupt = AppError.transient(
    'friend_duel.row_corrupt',
    'A stored friend duel row could not be read',
  );
}
