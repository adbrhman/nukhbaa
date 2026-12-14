import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_sheet_reader.dart';
import 'package:shared/shared.dart';

// NKtlg05b
/// Postgres adapter for [FriendDuelMonthReader] (tlg05b).
///
/// The room's rounds are the sheet reader's own
/// ([PostgresFriendDuelSheetReader.roomRoundsCte]), and the month of a round
/// is chosen as the month of a final is: the season, covering the round's
/// first kickoff, of the round's earliest fixture.
///
/// A round with no month is an error and never a row of zeros: the tie-break
/// that reads it writes a winner once.
///
/// Never throws; binds every value through a `@named` parameter. Reads only.
final class PostgresFriendDuelMonthReader implements FriendDuelMonthReader {
  /// Creates the reader over [_connection].
  const PostgresFriendDuelMonthReader(this._connection);

  final PostgresConnection _connection;

  /// The points of each asked player in the month of one room round, with
  /// how many months were found (0 or 1).
  static const String monthPointsSql =
      '''
${PostgresFriendDuelSheetReader.roomRoundsCte},
players AS (
  SELECT unnest(@user_ids::uuid[]) AS user_id
),
month_season AS (
  SELECT se.id
  FROM room_rounds rr
  JOIN room_fixtures v ON v.round_no = rr.round_no
  JOIN competition.season_fixtures sf ON sf.fixture_id = v.fixture_id
  JOIN competition.seasons se
    ON se.id = sf.season_id
   AND se.start_at <= rr.first_kickoff
   AND se.end_at > rr.first_kickoff
  WHERE rr.round_no = @round_no::integer
  ORDER BY v.kickoff_at, se.start_at, se.id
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
    'The round of the room has no monthly ranking',
  );

  static const AppError _corrupt = AppError.transient(
    'friend_duel.row_corrupt',
    'A stored friend duel month row could not be read',
  );

  @override
  Future<Result<Map<UserId, int>>> monthlyPointsOf({
    required FriendDuel duel,
    required List<UserId> players,
    required int roundNo,
  }) async {
    if (players.isEmpty) {
      return const Result.ok(<UserId, int>{});
    }
    final result = await _connection.query(
      monthPointsSql,
      parameters: {
        'duel_id': duel.id.value,
        'user_ids': [for (final player in players) player.value],
        'round_no': roundNo,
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
    if (points.length != players.toSet().length) {
      return const Result.err(_corrupt);
    }
    return Result.ok(Map<UserId, int>.unmodifiable(points));
  }
}
