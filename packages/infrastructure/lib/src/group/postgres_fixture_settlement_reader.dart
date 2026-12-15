import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

// NKsqd08d1
/// Postgres adapter for [FixtureSettlementReader] (sqd08d1,
/// docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// A fixture is settled by the definition the friend duel rooms use
/// (`PostgresFriendDuelSheetReader.roundsSql`): it has a result, no score of
/// it is still `pending`, and every prediction a player of the asked set made
/// on it has a stored score (the result is written before the scores). A
/// fixture nobody of the set predicted is settled once it has a result and
/// nothing is pending.
///
/// One statement answers both arrays (the fixtures and the players) however
/// many there are. It returns one row per asked fixture, so a fixture the
/// database does not know comes back as not settled and is simply left out of
/// the answer. The answer carries the caller's own spelling of each id.
///
/// A row for a fixture that was not asked, or of the wrong shape, is
/// `group_duel.row_corrupt`, never a short answer.
///
/// Never throws; binds every value through a `@named` parameter. Reads only.
final class PostgresFixtureSettlementReader implements FixtureSettlementReader {
  /// Creates the reader over [_connection].
  const PostgresFixtureSettlementReader(this._connection);

  final PostgresConnection _connection;

  /// Whether each asked fixture is settled for the asked players.
  static const String settledSql = '''
WITH asked AS (
  SELECT unnest(@fixture_ids::uuid[]) AS fixture_id
),
players AS (
  SELECT unnest(@user_ids::uuid[]) AS user_id
)
SELECT a.fixture_id::text AS fixture_id,
       (res.fixture_id IS NOT NULL
         AND NOT EXISTS (
           SELECT 1 FROM scoring.fixture_scores sp
           WHERE sp.fixture_id = a.fixture_id
             AND sp.grade = 'pending'
         )
         AND NOT EXISTS (
           SELECT 1
           FROM players pl
           JOIN competition.participants p ON p.user_id = pl.user_id
           JOIN prediction.fixture_predictions fp
             ON fp.participant_id = p.id AND fp.fixture_id = a.fixture_id
           WHERE NOT EXISTS (
             SELECT 1 FROM scoring.fixture_scores sm
             WHERE sm.fixture_id = fp.fixture_id
               AND sm.participant_id = fp.participant_id
           )
         )) AS settled
FROM asked a
LEFT JOIN scoring.fixture_results res ON res.fixture_id = a.fixture_id
''';

  static const AppError _corrupt = AppError.transient(
    'group_duel.row_corrupt',
    'A stored fixture settlement row could not be read',
  );

  @override
  Future<Result<Set<FixtureRef>>> settledAmong({
    required List<FixtureRef> fixtures,
    required List<UserId> players,
  }) async {
    if (fixtures.isEmpty) {
      return const Result.ok(<FixtureRef>{});
    }
    // The database spells an id in lower case; the caller's own spelling is
    // what goes back.
    final asked = <String, FixtureRef>{};
    for (final fixture in fixtures) {
      asked.putIfAbsent(fixture.value.toLowerCase(), () => fixture);
    }
    final users = <String>{for (final player in players) player.value};
    final result = await _connection.query(
      settledSql,
      parameters: {
        'fixture_ids': asked.keys.toList(),
        'user_ids': users.toList(),
      },
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final settled = <FixtureRef>{};
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final id = row['fixture_id']?.toString().toLowerCase();
      final Object? isSettled = row['settled'];
      final FixtureRef? fixture = id == null ? null : asked[id];
      if (fixture == null || isSettled is! bool) {
        return const Result.err(_corrupt);
      }
      if (isSettled) {
        settled.add(fixture);
      }
    }
    return Result.ok(Set<FixtureRef>.unmodifiable(settled));
  }
}
