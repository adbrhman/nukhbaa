import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for [FriendDuelDayStore] (0258).
///
/// One statement keeps the day and its list together, so a day is never kept
/// without its fixtures, and a day already kept is left as it is.
///
/// Total (Application ADR, Section 2): never throws.
final class PostgresFriendDuelDayStore implements FriendDuelDayStore {
  /// Creates the store over [_connection].
  const PostgresFriendDuelDayStore(this._connection);

  final PostgresConnection _connection;

  /// Keeps every due day with its fixtures and counts the days kept.
  static const String lockDueSql =
      '''
WITH playing AS (
  SELECT (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date AS day,
         fs.fixture_id, fs.kickoff_at
  FROM competition.fixture_schedules fs
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND EXISTS (
      SELECT 1 FROM competition.season_fixtures sf
      WHERE sf.fixture_id = fs.fixture_id
    )
),
due AS (
  SELECT o.day
  FROM playing o
  CROSS JOIN gamification.friend_duel_calendar c
  GROUP BY o.day, c.started_at
  HAVING count(*) >= ${FriendDuelPolicy.roundFixtures}
     AND min(o.kickoff_at) > c.started_at
     AND min(o.kickoff_at) <= now()
),
kept AS (
  INSERT INTO gamification.friend_duel_days (day)
  SELECT day FROM due
  ON CONFLICT (day) DO NOTHING
  RETURNING day
),
listed AS (
  INSERT INTO gamification.friend_duel_day_fixtures (day, fixture_id)
  SELECT k.day, o.fixture_id
  FROM kept k
  JOIN playing o ON o.day = k.day
)
SELECT count(*)::integer AS days FROM kept
''';

  @override
  Future<Result<int>> lockDue() async {
    final result = await _connection.query(lockDueSql);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    final days = rows.length == 1 ? rows.single['days'] : null;
    if (days is! int) {
      return const Result.err(
        AppError.transient(
          'friend_duel.row_corrupt',
          'The kept friend duel days could not be read',
        ),
      );
    }
    return Result.ok(days);
  }
}
