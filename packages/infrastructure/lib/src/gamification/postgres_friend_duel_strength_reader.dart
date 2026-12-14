import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

// NKtlg10b1
/// Postgres adapter for [FriendDuelStrengthReader] (tlg10b1).
///
/// The month is the season open at the asked instant that has fixtures --
/// the same definition `listOpenSeasonsWithFixtures` uses to enrol players,
/// which leaves out the league seasons the project carries but never runs.
/// The points are the sum of `leaderboard.season_fixture_standings` per user,
/// exactly as [PostgresFriendDuelMonthReader] reads them.
///
/// No open season is an error and never a row of zeros: zeros would read as
/// perfectly even teams (the port's contract).
///
/// Never throws; binds every value through a `@named` parameter. Reads only.
final class PostgresFriendDuelStrengthReader
    implements FriendDuelStrengthReader {
  /// Creates the reader over [_connection].
  const PostgresFriendDuelStrengthReader(this._connection);

  final PostgresConnection _connection;

  /// The points of each asked player in the month open at `@at`, with how
  /// many seasons were found (0 or 1).
  static const String strengthSql = '''
WITH players AS (
  SELECT unnest(@user_ids::uuid[]) AS user_id
),
month_season AS (
  SELECT s.id
  FROM competition.seasons s
  WHERE s.start_at <= @at::timestamptz
    AND s.end_at > @at::timestamptz
    AND EXISTS (
          SELECT 1 FROM competition.season_fixtures sf
          WHERE sf.season_id = s.id
        )
  ORDER BY s.start_at, s.id
  LIMIT 1
),
month_points AS (
  SELECT p.user_id, sum(f.total_points) AS total
  FROM month_season ms
  JOIN leaderboard.season_fixture_standings f ON f.season_id = ms.id
  JOIN competition.participants p ON p.id = f.participant_id
  GROUP BY p.user_id
)
SELECT pl.user_id::text AS user_id,
       COALESCE(mp.total, 0)::integer AS points,
       (SELECT count(*) FROM month_season)::integer AS months
FROM players pl
LEFT JOIN month_points mp ON mp.user_id = pl.user_id
''';

  static const AppError _monthMissing = AppError.invariant(
    'friend_duel.month_missing',
    'No monthly ranking is running',
  );

  static const AppError _corrupt = AppError.transient(
    'friend_duel.row_corrupt',
    'A stored friend duel strength row could not be read',
  );

  @override
  Future<Result<Map<UserId, int>>> currentPointsOf({
    required List<UserId> players,
    required DateTime at,
  }) async {
    if (players.isEmpty) {
      return const Result.ok(<UserId, int>{});
    }
    final asked = <String>{for (final player in players) player.value};
    final result = await _connection.query(
      strengthSql,
      parameters: {
        'user_ids': asked.toList(),
        'at': at.toUtc().toIso8601String(),
      },
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final points = <UserId, int>{};
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final Object? total = row['points'];
      final Object? months = row['months'];
      if (user is Err<UserId> || total is! int || months is! int) {
        return const Result.err(_corrupt);
      }
      if (months == 0) {
        return const Result.err(_monthMissing);
      }
      points[(user as Ok<UserId>).value] = total;
    }
    if (points.length != asked.length) {
      return const Result.err(_corrupt);
    }
    return Result.ok(Map<UserId, int>.unmodifiable(points));
  }
}
