import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for [WeekFixtureReader].
///
/// Lists the fixtures whose kickoff falls in a half-open span of time, from
/// `competition.fixture_schedules` (the kickoff index of migration 0049
/// serves the range). A hidden fixture (0098, 0107) and a test fixture never
/// count, exactly as in `PostgresFixtureTotalsReader`, so a week cannot hold
/// a match the monthly board leaves out. It only reads: it never scores and
/// never writes.
final class PostgresWeekFixtureReader implements WeekFixtureReader {
  /// Creates the reader over [_connection].
  const PostgresWeekFixtureReader(this._connection);

  final PostgresConnection _connection;

  static const String _fixturesSql = '''
SELECT sch.fixture_id::text AS fixture_id
FROM competition.fixture_schedules sch
WHERE sch.kickoff_at >= @from_at::timestamptz
  AND sch.kickoff_at < @to_at::timestamptz
  AND sch.hidden_at IS NULL
  AND NOT sch.is_test
ORDER BY sch.kickoff_at, sch.fixture_id
''';

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    if (!fromAt.isBefore(toAt)) {
      return const Result.ok(<FixtureRef>[]);
    }
    final result = await _connection.query(
      _fixturesSql,
      parameters: {'from_at': fromAt.toUtc(), 'to_at': toAt.toUtc()},
    );
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>(:final value) => _mapFixtures(value),
    };
  }

  static Result<List<FixtureRef>> _mapFixtures(
    List<Map<String, dynamic>> rows,
  ) {
    final fixtures = <FixtureRef>[];
    for (final row in rows) {
      final parsed = FixtureRef.tryParse(row['fixture_id']?.toString());
      if (parsed is Err<FixtureRef>) {
        return Result.err(_corrupt('fixture_id', parsed.error.message));
      }
      fixtures.add((parsed as Ok<FixtureRef>).value);
    }
    return Result.ok(List<FixtureRef>.unmodifiable(fixtures));
  }
}

/// Postgres adapter for [WeekTotalsReader].
///
/// Sums the stored fixture scores per **player** inside the database: one
/// row per player on the wire, however many months' participants the player
/// has among the fixtures (a player has one participant per month, so a week
/// across two months would otherwise list the player twice). The grade
/// buckets are the ones `PostgresFixtureTotalsReader` uses: `decided`
/// excludes `pending`. Streak bonuses are not summed (migration 0072).
///
/// The line names the participant of the player's latest season (the newest
/// `competition.seasons.created_at`) to carry the display name and picture,
/// and the account's creation time for the oldest-account tie-break. A
/// suspended or hidden account is off the board (0085, 0207), and so is a
/// hidden or test fixture (0107), as on the monthly board.
final class PostgresWeekTotalsReader implements WeekTotalsReader {
  /// Creates the reader over [_connection].
  const PostgresWeekTotalsReader(this._connection);

  final PostgresConnection _connection;

  static const String _totalsSql = '''
WITH scored AS (
  SELECT fs.participant_id, fs.points, fs.grade
  FROM scoring.fixture_scores fs
  WHERE fs.fixture_id = ANY(@fixture_ids::uuid[])
    AND NOT EXISTS (
      SELECT 1
      FROM competition.fixture_schedules sch
      WHERE sch.fixture_id = fs.fixture_id
        AND (sch.hidden_at IS NOT NULL OR sch.is_test)
    )
),
per_user AS (
  SELECT p.user_id,
         sum(sc.points)::bigint AS total_points,
         count(*)::bigint AS fixtures_scored,
         count(*) FILTER (WHERE sc.grade = 'exact_scoreline')::bigint
           AS exact_count,
         count(*) FILTER (
           WHERE sc.grade IN ('exact_scoreline', 'correct_outcome', 'incorrect')
         )::bigint AS decided_count,
         count(*) FILTER (WHERE sc.grade = 'correct_outcome')::bigint
           AS outcome_count
  FROM scored sc
  JOIN competition.participants p
    ON p.id = sc.participant_id
  GROUP BY p.user_id
)
SELECT pu.user_id::text AS user_id,
       latest.participant_id::text AS participant_id,
       pu.total_points,
       pu.fixtures_scored,
       pu.exact_count,
       pu.decided_count,
       pu.outcome_count,
       u.created_at AS joined_at
FROM per_user pu
JOIN identity.users u
  ON u.id = pu.user_id
 AND u.status <> 'suspended' AND u.hidden_at IS NULL
CROSS JOIN LATERAL (
  SELECT lp.id AS participant_id
  FROM competition.participants lp
  JOIN competition.seasons s
    ON s.id = lp.season_id
  WHERE lp.user_id = pu.user_id
  ORDER BY s.created_at DESC, lp.id DESC
  LIMIT 1
) latest
ORDER BY pu.user_id
''';

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async {
    if (fixtures.isEmpty) {
      return const Result.ok(<WeekPlayerTotals>[]);
    }
    final result = await _connection.query(
      _totalsSql,
      parameters: {
        'fixture_ids': [for (final fixture in fixtures) fixture.value],
      },
    );
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>(:final value) => _mapAll(value),
    };
  }

  static Result<List<WeekPlayerTotals>> _mapAll(
    List<Map<String, dynamic>> rows,
  ) {
    final mapped = <WeekPlayerTotals>[];
    for (final row in rows) {
      final userResult = UserId.tryParse(row['user_id']?.toString());
      if (userResult is Err<UserId>) {
        return Result.err(_corrupt('user_id', userResult.error.message));
      }
      final participantResult = ParticipantId.tryParse(
        row['participant_id']?.toString(),
      );
      if (participantResult is Err<ParticipantId>) {
        return Result.err(
          _corrupt('participant_id', participantResult.error.message),
        );
      }
      final totalPoints = _readInt(row['total_points']);
      final fixturesScored = _readInt(row['fixtures_scored']);
      final exactCount = _readInt(row['exact_count']);
      final decidedCount = _readInt(row['decided_count']);
      if (totalPoints == null ||
          fixturesScored == null ||
          exactCount == null ||
          decidedCount == null) {
        return Result.err(_corrupt('counts', 'not an integer'));
      }
      final totals = WeekPlayerTotals.of(
        userId: (userResult as Ok<UserId>).value,
        participantId: (participantResult as Ok<ParticipantId>).value,
        totalPoints: totalPoints,
        fixturesScored: fixturesScored,
        exactCount: exactCount,
        decidedCount: decidedCount,
        outcomeCount: _readInt(row['outcome_count']) ?? 0,
        joinedAt: _readTime(row['joined_at']),
      );
      if (totals is Err<WeekPlayerTotals>) {
        return Result.err(totals.error);
      }
      mapped.add((totals as Ok<WeekPlayerTotals>).value);
    }
    return Result.ok(List<WeekPlayerTotals>.unmodifiable(mapped));
  }
}

int? _readInt(Object? raw) {
  if (raw is int) {
    return raw;
  }
  if (raw is BigInt && raw.isValidInt) {
    return raw.toInt();
  }
  if (raw is String) {
    return int.tryParse(raw);
  }
  return null;
}

DateTime? _readTime(Object? raw) {
  if (raw is DateTime) {
    return raw.toUtc();
  }
  if (raw is String) {
    return DateTime.tryParse(raw)?.toUtc();
  }
  return null;
}

AppError _corrupt(String field, String detail) => AppError.transient(
  'leaderboard.row_corrupt',
  'Stored week rows have invalid $field: $detail',
);
