import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_store.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

// NKtlg05a
/// Postgres adapter for [FriendDuelTieStore] (tlg05a; migration 0244).
///
/// Every write is one transaction that locks the room's row first
/// ([PostgresFriendDuelStore.lockSql]), so it never races the owner's
/// suspension or another run of the job. A leg's result and a tie's winner
/// are written only while they are empty. The database refusals arrive as
/// constraint names and become typed errors ([refusalOf]).
///
/// Never throws; binds every value through a `@named` parameter.
final class PostgresFriendDuelTieStore implements FriendDuelTieStore {
  /// Creates the store over [_connection].
  const PostgresFriendDuelTieStore(this._connection);

  final PostgresConnection _connection;

  /// Every tie of one room with its legs, by stage, place and leg.
  static const String tiesSql = '''
SELECT t.id::text AS id, t.stage::integer AS stage,
       t.place::integer AS place,
       t.first_team_id::text AS first_team_id,
       t.second_team_id::text AS second_team_id,
       t.winner_team_id::text AS winner_team_id, t.decided_by,
       l.leg_no::integer AS leg_no, l.round_no::integer AS round_no,
       l.host_team_id::text AS host_team_id,
       l.first_points, l.second_points
FROM gamification.friend_duel_ties t
LEFT JOIN gamification.friend_duel_tie_legs l ON l.tie_id = t.id
WHERE t.duel_id = @id::uuid
ORDER BY t.stage, t.place, l.leg_no
''';

  /// The room of one tie; it never changes.
  static const String duelOfTieSql = '''
SELECT t.duel_id::text AS duel_id
FROM gamification.friend_duel_ties t
WHERE t.id = @tie_id::uuid
''';

  /// Whether a stage of one room is drawn.
  static const String stageSql = '''
SELECT 1 AS drawn
FROM gamification.friend_duel_ties t
WHERE t.duel_id = @id::uuid AND t.stage = @stage::smallint
LIMIT 1
''';

  /// One drawn tie; a bye is born decided.
  static const String insertTieSql = '''
INSERT INTO gamification.friend_duel_ties
  (id, duel_id, stage, place, first_team_id, second_team_id,
   winner_team_id, decided_by, decided_at, created_at)
VALUES (@tie_id::uuid, @id::uuid, @stage::smallint, @place::smallint,
        @first_team_id::uuid, @second_team_id::uuid,
        @winner_team_id::uuid, @decided_by::text,
        @decided_at::timestamptz, @at::timestamptz)
''';

  /// One leg, born unsettled.
  static const String insertLegSql = '''
INSERT INTO gamification.friend_duel_tie_legs
  (tie_id, leg_no, round_no, host_team_id)
VALUES (@tie_id::uuid, @leg_no::smallint, @round_no::smallint,
        @host_team_id::uuid)
''';

  /// The result of one leg; no row comes back when it is already written.
  static const String settleLegSql = '''
UPDATE gamification.friend_duel_tie_legs
SET first_points = @first_points::integer,
    second_points = @second_points::integer,
    settled_at = @at::timestamptz
WHERE tie_id = @tie_id::uuid AND leg_no = @leg_no::smallint
  AND settled_at IS NULL
RETURNING leg_no::integer AS leg_no
''';

  /// The winner of one tie; no row comes back when it already has one.
  static const String decideSql = '''
UPDATE gamification.friend_duel_ties
SET winner_team_id = @winner_team_id::uuid,
    decided_by = @decided_by::text,
    decided_at = @at::timestamptz
WHERE id = @tie_id::uuid AND winner_team_id IS NULL
RETURNING id::text AS id
''';

  /// The typed error of a database refusal named [constraint], or null when
  /// none is named for it.
  static AppError? refusalOf(String? constraint) {
    if (constraint == null) {
      return null;
    }
    if (constraint == 'friend_duel_ties_place_uniq') {
      return _stageExists;
    }
    if (constraint.startsWith('friend_duel_ties_') ||
        constraint.startsWith('friend_duel_tie_legs_')) {
      return _refused;
    }
    return PostgresFriendDuelStore.refusalOf(constraint);
  }

  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async {
    final result = await _connection.query(
      tiesSql,
      parameters: {'id': duelId.value},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final heads = <String, Map<String, dynamic>>{};
    final legs = <String, List<FriendDuelTieLeg>>{};
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final key = row['id']?.toString() ?? '';
      heads.putIfAbsent(key, () => row);
      final own = legs.putIfAbsent(key, () => <FriendDuelTieLeg>[]);
      if (row['leg_no'] == null) {
        continue;
      }
      final leg = _leg(row);
      if (leg == null) {
        return const Result.err(_corrupt);
      }
      own.add(leg);
    }
    final ties = <FriendDuelTie>[];
    for (final MapEntry(:key, :value) in heads.entries) {
      final tie = _tie(value, legs[key] ?? const <FriendDuelTieLeg>[]);
      if (tie == null) {
        return const Result.err(_corrupt);
      }
      ties.add(tie);
    }
    return Result.ok(List<FriendDuelTie>.unmodifiable(ties));
  }

  @override
  Future<Result<void>> addStage({
    required FriendDuelId duelId,
    required List<FriendDuelTie> ties,
    required DateTime at,
  }) async {
    if (ties.isEmpty) {
      return const Result.err(_refused);
    }
    return _onRoom(duelId, (tx) async {
      final drawn = await tx.query(
        stageSql,
        parameters: {'id': duelId.value, 'stage': ties.first.stage},
      );
      if (drawn is Err<List<Map<String, dynamic>>>) {
        return Result.err(drawn.error);
      }
      if ((drawn as Ok<List<Map<String, dynamic>>>).value.isNotEmpty) {
        return const Result.err(_stageExists);
      }
      for (final tie in ties) {
        var error = await _write(tx, insertTieSql, {
          'tie_id': tie.id.value,
          'id': duelId.value,
          'stage': tie.stage,
          'place': tie.place,
          'first_team_id': tie.firstTeamId.value,
          'second_team_id': tie.secondTeamId?.value,
          'winner_team_id': tie.winnerTeamId?.value,
          'decided_by': tie.decidedBy?.code,
          'decided_at': tie.winnerTeamId == null ? null : at.toUtc(),
          'at': at.toUtc(),
        });
        for (final leg in tie.legs) {
          error ??= await _write(tx, insertLegSql, {
            'tie_id': tie.id.value,
            'leg_no': leg.legNo,
            'round_no': leg.roundNo,
            'host_team_id': leg.hostTeamId?.value,
          });
        }
        if (error != null) {
          return Result.err(error);
        }
      }
      return const Result.ok(null);
    });
  }

  @override
  Future<Result<void>> addExtraTime({
    required FriendDuelTieId tieId,
    required int roundNo,
  }) => _onTie(tieId, (tx) async {
    final error = await _write(tx, insertLegSql, {
      'tie_id': tieId.value,
      'leg_no': 3,
      'round_no': roundNo,
      'host_team_id': null,
    });
    return error == null ? const Result.ok(null) : Result.err(error);
  });

  @override
  Future<Result<void>> settleLeg({
    required FriendDuelTieId tieId,
    required int legNo,
    required int firstPoints,
    required int secondPoints,
    required DateTime at,
  }) => _onTie(
    tieId,
    (tx) => _once(tx, settleLegSql, {
      'tie_id': tieId.value,
      'leg_no': legNo,
      'first_points': firstPoints,
      'second_points': secondPoints,
      'at': at.toUtc(),
    }, _legSettled),
  );

  @override
  Future<Result<void>> decideTie({
    required FriendDuelTieId tieId,
    required FriendDuelTeamId winner,
    required FriendDuelTieDecidedBy decidedBy,
    required DateTime at,
  }) => _onTie(
    tieId,
    (tx) => _once(tx, decideSql, {
      'tie_id': tieId.value,
      'winner_team_id': winner.value,
      'decided_by': decidedBy.code,
      'at': at.toUtc(),
    }, _tieDecided),
  );

  /// Runs [write] on the room of the tie [tieId], under the room's lock.
  Future<Result<void>> _onTie(
    FriendDuelTieId tieId,
    Future<Result<void>> Function(DbExecutor tx) write,
  ) async {
    final read = await _connection.query(
      duelOfTieSql,
      parameters: {'tie_id': tieId.value},
    );
    if (read is Err<List<Map<String, dynamic>>>) {
      return Result.err(read.error);
    }
    final rows = (read as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return const Result.err(_tieNotFound);
    }
    final duel = FriendDuelId.tryParse(rows.first['duel_id']?.toString());
    if (duel is Err<FriendDuelId>) {
      return const Result.err(_corrupt);
    }
    return _onRoom((duel as Ok<FriendDuelId>).value, write);
  }

  /// Locks the room's row, refuses a room that is gone or suspended, then
  /// runs [write]. An [Err] rolls the whole transaction back.
  Future<Result<void>> _onRoom(
    FriendDuelId id,
    Future<Result<void>> Function(DbExecutor tx) write,
  ) async {
    final result = await _connection.runInTransaction<void>((tx) async {
      final locked = await tx.query(
        PostgresFriendDuelStore.lockSql,
        parameters: {'id': id.value},
      );
      if (locked is Err<List<Map<String, dynamic>>>) {
        return Result.err(locked.error);
      }
      final rows = (locked as Ok<List<Map<String, dynamic>>>).value;
      if (rows.isEmpty) {
        return const Result.err(_roomNotFound);
      }
      final duel = PostgresFriendDuelStore.duelOf(rows.first);
      if (duel == null) {
        return const Result.err(_corrupt);
      }
      if (duel.isDeleted) {
        return const Result.err(_roomNotFound);
      }
      if (duel.isSuspended) {
        return const Result.err(_suspended);
      }
      return write(tx);
    });
    return switch (result) {
      Ok<void>() => result,
      Err<void>(:final error) => Result.err(_typed(error)),
    };
  }

  /// A write that answers one row, or [already] when it answers none.
  static Future<Result<void>> _once(
    DbExecutor db,
    String sql,
    Map<String, Object?> parameters,
    AppError already,
  ) async {
    final result = await db.query(sql, parameters: parameters);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    return (result as Ok<List<Map<String, dynamic>>>).value.isEmpty
        ? Result.err(already)
        : const Result.ok(null);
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

  static FriendDuelTeamId? _team(Object? raw) {
    if (raw == null) {
      return null;
    }
    final parsed = FriendDuelTeamId.tryParse(raw.toString());
    return parsed is Err<FriendDuelTeamId>
        ? null
        : (parsed as Ok<FriendDuelTeamId>).value;
  }

  static FriendDuelTieLeg? _leg(Map<String, dynamic> row) {
    final Object? legNo = row['leg_no'];
    final Object? roundNo = row['round_no'];
    final Object? hostRaw = row['host_team_id'];
    final Object? first = row['first_points'];
    final Object? second = row['second_points'];
    final host = _team(hostRaw);
    if (legNo is! int ||
        roundNo is! int ||
        (hostRaw != null && host == null) ||
        (first != null && first is! int) ||
        (second != null && second is! int)) {
      return null;
    }
    return FriendDuelTieLeg(
      legNo: legNo,
      roundNo: roundNo,
      hostTeamId: host,
      firstPoints: first as int?,
      secondPoints: second as int?,
    );
  }

  static FriendDuelTie? _tie(
    Map<String, dynamic> row,
    List<FriendDuelTieLeg> legs,
  ) {
    final id = FriendDuelTieId.tryParse(row['id']?.toString());
    final Object? stage = row['stage'];
    final Object? place = row['place'];
    final Object? secondRaw = row['second_team_id'];
    final Object? winnerRaw = row['winner_team_id'];
    final Object? code = row['decided_by'];
    final first = _team(row['first_team_id']);
    final second = _team(secondRaw);
    final winner = _team(winnerRaw);
    FriendDuelTieDecidedBy? decidedBy;
    for (final value in FriendDuelTieDecidedBy.values) {
      if (value.code == code) {
        decidedBy = value;
      }
    }
    if (id is Err<FriendDuelTieId> ||
        stage is! int ||
        place is! int ||
        first == null ||
        (secondRaw != null && second == null) ||
        (winnerRaw != null && winner == null) ||
        (code != null && decidedBy == null)) {
      return null;
    }
    return FriendDuelTie(
      id: (id as Ok<FriendDuelTieId>).value,
      stage: stage,
      place: place,
      firstTeamId: first,
      secondTeamId: second,
      winnerTeamId: winner,
      decidedBy: decidedBy,
      legs: List<FriendDuelTieLeg>.unmodifiable(legs),
    );
  }

  static AppError _typed(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return refusalOf(cause.constraintName) ?? error;
  }

  static const AppError _stageExists = AppError.invariant(
    'friend_duel.stage_exists',
    'The stage of the room is already drawn',
  );

  static const AppError _refused = AppError.invariant(
    'friend_duel.tie_refused',
    'The write breaks a rule of the tie tables',
  );

  static const AppError _legSettled = AppError.invariant(
    'friend_duel.leg_settled',
    'The result of the leg is already written',
  );

  static const AppError _tieDecided = AppError.invariant(
    'friend_duel.tie_decided',
    'The tie already has its winner',
  );

  static const AppError _tieNotFound = AppError.invariant(
    'friend_duel.tie_not_found',
    'There is no such tie',
  );

  static const AppError _roomNotFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _suspended = AppError.invariant(
    'friend_duel.suspended',
    'The room is suspended',
  );

  static const AppError _corrupt = AppError.transient(
    'friend_duel.row_corrupt',
    'A stored friend duel row could not be read',
  );
}
