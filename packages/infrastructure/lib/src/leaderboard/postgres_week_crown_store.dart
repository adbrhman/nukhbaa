import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

// NK416_03
/// Postgres adapter for [WeekCrownStore] (script 416).
///
/// Where a week stands for its crowning, read uncached over the same
/// fixtures [PostgresWeekFixtureReader] lists: the kickoff falls inside the
/// week and the fixture is neither hidden nor a test (0098, 0107), so the
/// state can never speak of a match the board leaves out. The queries are
/// the month's (`competition.month_crown_state`, `month_crown_rescore` and
/// `month_results_after`, migration 0199) restricted to the week's span by
/// kickoff instead of by season, so migration 0231 needs nothing added. A
/// result still counts for the week when its fixture belongs to either of
/// two months.
///
/// Total: never throws, binds every value through a `@named` parameter.
final class PostgresWeekCrownStore implements WeekCrownStore {
  /// Creates the store over [_connection].
  const PostgresWeekCrownStore(this._connection);

  final PostgresConnection _connection;

  /// The fixtures of the week's span, shown and not a test.
  static const String _inWeek = '''
sch.kickoff_at >= @from_at::timestamptz
  AND sch.kickoff_at < @to_at::timestamptz
  AND sch.hidden_at IS NULL
  AND NOT sch.is_test''';

  /// The week's results whose points are not all in (at most 50, oldest
  /// kickoff first): a prediction with no score, a pending score, a score
  /// older than its result, or a ledger total that differs from the score.
  /// The ledger is compared without its streak bonuses, which ride on a
  /// fixture but are not its score (as `month_crown_rescore`).
  static const String rescoreSql =
      '''
SELECT sch.fixture_id::text AS fixture_id
FROM competition.fixture_schedules sch
JOIN scoring.fixture_results r ON r.fixture_id = sch.fixture_id
WHERE $_inWeek
  AND EXISTS (
    SELECT 1
    FROM prediction.fixture_predictions fp
    LEFT JOIN scoring.fixture_scores sc
      ON sc.fixture_id = fp.fixture_id
     AND sc.participant_id = fp.participant_id
    WHERE fp.fixture_id = sch.fixture_id
      AND (sc.fixture_id IS NULL
           OR sc.grade = 'pending'
           OR sc.scored_at < r.updated_at
           OR coalesce((
                SELECT sum(e.amount)
                FROM ledger.fixture_point_entries e
                WHERE e.fixture_id = fp.fixture_id
                  AND e.participant_id = fp.participant_id
                  AND e.entry_kind <> 'streak_bonus'), 0) <> sc.points)
  )
ORDER BY sch.kickoff_at, sch.fixture_id
LIMIT 50
''';

  /// Where one week stands: waiting is a match without a result that kicked
  /// off less than the postponement hours ago; skipped is one without a
  /// result that did not (postponed or cancelled).
  static const String stateSql =
      '''
WITH fx AS (
  SELECT sch.fixture_id,
         sch.kickoff_at,
         sch.home_team || ' × ' || sch.away_team AS match,
         r.fixture_id IS NOT NULL AS has_result,
         greatest(r.created_at, r.updated_at) AS written_at
  FROM competition.fixture_schedules sch
  LEFT JOIN scoring.fixture_results r ON r.fixture_id = sch.fixture_id
  WHERE $_inWeek
),
open_fx AS (
  SELECT fx.*,
         (fx.kickoff_at
            > @now::timestamptz
              - make_interval(hours => @postponed_hours::int)) AS is_waiting
  FROM fx
  WHERE NOT fx.has_result
)
SELECT
  (SELECT count(*)::int FROM fx) AS fixtures,
  (SELECT count(*)::int FROM open_fx WHERE is_waiting) AS waiting,
  (SELECT string_agg(w.match, '، ' ORDER BY w.kickoff_at)
     FROM (SELECT * FROM open_fx WHERE is_waiting
           ORDER BY kickoff_at LIMIT 10) w) AS waiting_names,
  (SELECT count(*)::int FROM open_fx WHERE NOT is_waiting) AS skipped,
  (SELECT string_agg(k.match, '، ' ORDER BY k.kickoff_at)
     FROM (SELECT * FROM open_fx WHERE NOT is_waiting
           ORDER BY kickoff_at LIMIT 10) k) AS skipped_names,
  (SELECT max(written_at) FROM fx) AS last_result_at,
  (SELECT count(*)::int FROM ($rescoreSql) rq) AS rescore
''';

  /// The latest result write of the week after the crowning.
  static const String writtenAfterSql =
      '''
SELECT max(greatest(r.created_at, r.updated_at)) AS written_at
FROM competition.fixture_schedules sch
JOIN scoring.fixture_results r ON r.fixture_id = sch.fixture_id
WHERE $_inWeek
  AND greatest(r.created_at, r.updated_at) > @since::timestamptz
''';

  @override
  Future<Result<WeekCrownState>> stateOf({
    required WeekWindow week,
    required DateTime now,
    required Duration postponedAfter,
  }) async {
    final result = await _connection.query(
      stateSql,
      parameters: {
        'from_at': week.startAt,
        'to_at': week.endAt,
        'now': now.toUtc(),
        'postponed_hours': postponedAfter.inHours,
      },
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return Result.err(_corrupt('state'));
    }
    final row = rows.first;
    final int? fixtures = _int(row['fixtures']);
    final int? waiting = _int(row['waiting']);
    final int? skipped = _int(row['skipped']);
    final int? rescore = _int(row['rescore']);
    if (fixtures == null ||
        waiting == null ||
        skipped == null ||
        rescore == null) {
      return Result.err(_corrupt('state'));
    }
    final Object? lastResultAt = row['last_result_at'];
    return Result.ok(
      WeekCrownState(
        fixtures: fixtures,
        waiting: waiting,
        waitingNames: row['waiting_names'] as String?,
        skipped: skipped,
        skippedNames: row['skipped_names'] as String?,
        lastResultAt: lastResultAt is DateTime ? lastResultAt.toUtc() : null,
        rescore: rescore,
      ),
    );
  }

  @override
  Future<Result<List<FixtureRef>>> toRescore(WeekWindow week) async {
    final result = await _connection.query(
      rescoreSql,
      parameters: {'from_at': week.startAt, 'to_at': week.endAt},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final out = <FixtureRef>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final Object? fixtureId = row['fixture_id'];
      if (fixtureId is! String) {
        return Result.err(_corrupt('fixture'));
      }
      out.add(FixtureRef(fixtureId));
    }
    return Result.ok(List<FixtureRef>.unmodifiable(out));
  }

  @override
  Future<Result<DateTime?>> resultsWrittenAfter({
    required WeekWindow week,
    required DateTime since,
  }) async {
    final result = await _connection.query(
      writtenAfterSql,
      parameters: {
        'from_at': week.startAt,
        'to_at': week.endAt,
        'since': since.toUtc(),
      },
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    final Object? writtenAt = rows.isEmpty ? null : rows.first['written_at'];
    return Result.ok(writtenAt is DateTime ? writtenAt.toUtc() : null);
  }

  static AppError _corrupt(String what) => AppError.transient(
    'week.crown_row_corrupt',
    'a week crown $what could not be read',
  );

  static int? _int(Object? value) => switch (value) {
    final int v => v,
    final BigInt v => v.toInt(),
    _ => null,
  };
}
