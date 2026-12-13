import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_sheet_reader.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_round_fixture_reader.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for [FriendDuelPickReader] (fdl26b2). It reads; it
/// writes nothing and scores nothing.
///
/// **The round.** Round `round` of a room is the row of the room's rounds
/// ([PostgresFriendDuelSheetReader.roomRoundsCte], the one expression the
/// sheet, the scores and the finalists share) whose number it is, the
/// final's being the room's size. A locked round's fixtures are its frozen
/// list (`h2h_round_fixtures`); an unlocked round's are the visible,
/// non-test fixtures of its Riyadh day, the list the head-to-head league
/// would freeze now. A fixture that left the round's day, was hidden, is a
/// test fixture or had no result by the end of the Riyadh day after the
/// round's comes back with `counted` false. A round the room does not have
/// yet has no row, so no fixture.
///
/// **The picks** are the head-to-head league's own statement
/// ([PostgresH2hRoundFixtureReader.picksSql]): one per player and fixture,
/// over every participation the player holds, the goals and the double of
/// the first submitted prediction, the stored points summed.
///
/// **Secrecy.** The reader's own rows come always. The opponent's are
/// selected only for a fixture whose kickoff is at or before `@now` -- the
/// server clock the use-case passes, which then checks the same rule again.
/// A fixture with no kickoff, one that has not kicked off, and a null
/// opponent never bring that row out of the database.
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2).
final class PostgresFriendDuelPickReader implements FriendDuelPickReader {
  /// Creates the reader over [_connection].
  const PostgresFriendDuelPickReader(this._connection);

  final PostgresConnection _connection;

  /// The fixtures of round `@round` of the room `@duel_id`, by kickoff.
  static const String fixturesSql =
      '''
${PostgresFriendDuelSheetReader.roomRoundsCte},
picked AS (
  SELECT rr.round_id, rr.day, rr.locked
  FROM room_rounds rr
  WHERE rr.round_no = @round::integer
),
round_list AS (
  SELECT f.fixture_id
  FROM picked pk
  JOIN gamification.h2h_round_fixtures f ON f.round_id = pk.round_id
  WHERE pk.locked
  UNION
  SELECT fs.fixture_id
  FROM picked pk
  JOIN competition.fixture_schedules fs
    ON (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = pk.day
  WHERE NOT pk.locked
    AND fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND EXISTS (
      SELECT 1 FROM competition.season_fixtures sf
      WHERE sf.fixture_id = fs.fixture_id
    )
)
SELECT fs.fixture_id::text    AS fixture_id,
       fs.home_team           AS home_team,
       fs.away_team           AS away_team,
       fs.home_team_id::text  AS home_team_id,
       fs.away_team_id::text  AS away_team_id,
       fs.kickoff_at          AS kickoff_at,
       COALESCE(
         fs.hidden_at IS NULL
           AND NOT fs.is_test
           AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = pk.day
           AND (res.created_at
                  < ((pk.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh')
                OR now()
                  < ((pk.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh')),
         false)               AS counted,
       res.home_goals         AS home_goals,
       res.away_goals         AS away_goals
FROM round_list l
CROSS JOIN picked pk
JOIN competition.fixture_schedules fs ON fs.fixture_id = l.fixture_id
LEFT JOIN scoring.fixture_results res ON res.fixture_id = l.fixture_id
ORDER BY fs.kickoff_at NULLS LAST, fs.fixture_id
''';

  /// The picks of the reader and, for a fixture that has kicked off, of the
  /// opponent: the head-to-head league's statement, unchanged.
  static const String picksSql = PostgresH2hRoundFixtureReader.picksSql;

  // NKtmd09d6a
  /// The picks of the reader and, for a fixture that has kicked off, of the
  /// players in `@others` (their ids, comma separated): the statement of
  /// [picksSql] with its one opponent replaced by that list.
  static final String teamPicksSql = picksSql.replaceFirst(
    'p.user_id = @opponent::uuid',
    "p.user_id = ANY(string_to_array(@others::text, ',')::uuid[])",
  );

  static const String _corruptCode = 'friend_duel.row_corrupt';

  @override
  Future<Result<List<H2hRoundFixture>>> fixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required UserId? opponent,
    required DateTime nowUtc,
  }) async {
    final fixturesResult = await _connection.query(
      fixturesSql,
      parameters: {'duel_id': duel.id.value, 'round': round},
    );
    if (fixturesResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(fixturesResult.error);
    }
    final rows = (fixturesResult as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return const Result.ok(<H2hRoundFixture>[]);
    }

    final ids = <String>[];
    for (final row in rows) {
      final id = row['fixture_id']?.toString();
      if (id == null || id.isEmpty) {
        return Result.err(_corrupt('fixture'));
      }
      ids.add(id);
    }

    final picksResult = await _connection.query(
      picksSql,
      parameters: {
        'fixture_ids': ids.join(','),
        'reader': reader.value,
        'opponent': opponent?.value,
        'now': nowUtc.toUtc(),
      },
    );
    if (picksResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(picksResult.error);
    }
    final folded = _fold((picksResult as Ok<List<Map<String, dynamic>>>).value);
    if (folded is Err<Map<String, _Pick>>) {
      return Result.err(folded.error);
    }
    final picks = (folded as Ok<Map<String, _Pick>>).value;

    final fixtures = <H2hRoundFixture>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final id = ids[i];
      fixtures.add(
        H2hRoundFixture(
          fixtureId: id,
          homeTeam: row['home_team']?.toString() ?? '',
          awayTeam: row['away_team']?.toString() ?? '',
          homeTeamId: row['home_team_id']?.toString(),
          awayTeamId: row['away_team_id']?.toString(),
          kickoffAt: _timestamp(row['kickoff_at']),
          counted: row['counted'] == true,
          homeGoals: _int(row['home_goals']),
          awayGoals: _int(row['away_goals']),
          mine: picks[_key(reader, id)]?.toPick(),
          theirs: opponent == null ? null : picks[_key(opponent, id)]?.toPick(),
        ),
      );
    }
    return Result.ok(List<H2hRoundFixture>.unmodifiable(fixtures));
  }

  // NKtmd09d6a
  @override
  Future<Result<List<FriendDuelTeamFixture>>> teamFixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required List<UserId> others,
    required DateTime nowUtc,
  }) async {
    final fixturesResult = await _connection.query(
      fixturesSql,
      parameters: {'duel_id': duel.id.value, 'round': round},
    );
    if (fixturesResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(fixturesResult.error);
    }
    final rows = (fixturesResult as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return const Result.ok(<FriendDuelTeamFixture>[]);
    }

    final ids = <String>[];
    for (final row in rows) {
      final id = row['fixture_id']?.toString();
      if (id == null || id.isEmpty) {
        return Result.err(_corrupt('fixture'));
      }
      ids.add(id);
    }

    // The reader's own pick comes through `@reader`; he is not one of the
    // others.
    final asked = <UserId>{
      for (final user in others)
        if (user != reader) user,
    };
    final picksResult = await _connection.query(
      teamPicksSql,
      parameters: {
        'fixture_ids': ids.join(','),
        'reader': reader.value,
        'others': asked.map((user) => user.value).join(','),
        'now': nowUtc.toUtc(),
      },
    );
    if (picksResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(picksResult.error);
    }
    final folded = _fold((picksResult as Ok<List<Map<String, dynamic>>>).value);
    if (folded is Err<Map<String, _Pick>>) {
      return Result.err(folded.error);
    }
    final picks = (folded as Ok<Map<String, _Pick>>).value;

    final fixtures = <FriendDuelTeamFixture>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final id = ids[i];
      fixtures.add(
        FriendDuelTeamFixture(
          fixtureId: id,
          homeTeam: row['home_team']?.toString() ?? '',
          awayTeam: row['away_team']?.toString() ?? '',
          homeTeamId: row['home_team_id']?.toString(),
          awayTeamId: row['away_team_id']?.toString(),
          kickoffAt: _timestamp(row['kickoff_at']),
          counted: row['counted'] == true,
          homeGoals: _int(row['home_goals']),
          awayGoals: _int(row['away_goals']),
          mine: picks[_key(reader, id)]?.toPick(),
          others: {
            for (final user in asked)
              if (picks[_key(user, id)] case final pick?) user: pick.toPick(),
          },
        ),
      );
    }
    return Result.ok(List<FriendDuelTeamFixture>.unmodifiable(fixtures));
  }

  // NKtmd09d6a
  /// The picks in [rows] by player and fixture: the participations of one
  /// player on one fixture folded into one pick (the first one's goals and
  /// double, the points added up).
  static Result<Map<String, _Pick>> _fold(List<Map<String, dynamic>> rows) {
    final picks = <String, _Pick>{};
    for (final row in rows) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final fixture = row['fixture_id']?.toString();
      final home = _int(row['home_goals']);
      final away = _int(row['away_goals']);
      if (user is Err<UserId> ||
          fixture == null ||
          home == null ||
          away == null) {
        return Result.err(_corrupt('prediction'));
      }
      final key = _key((user as Ok<UserId>).value, fixture);
      final points = _int(row['points']);
      final exact = row['exact'] == true;
      final known = picks[key];
      if (known == null) {
        picks[key] = _Pick(
          homeGoals: home,
          awayGoals: away,
          isDouble: row['is_double'] == true,
          points: points,
          exact: exact,
        );
      } else {
        known
          ..points = _sum(known.points, points)
          ..exact = known.exact || exact;
      }
    }

    return Result.ok(picks);
  }

  static String _key(UserId user, String fixture) => '${user.value}|$fixture';

  static int? _sum(int? a, int? b) {
    if (a == null) {
      return b;
    }
    if (b == null) {
      return a;
    }
    return a + b;
  }

  static int? _int(Object? raw) {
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

  static DateTime? _timestamp(Object? raw) {
    if (raw == null) {
      return null;
    }
    if (raw is DateTime) {
      return raw.toUtc();
    }
    return DateTime.tryParse(raw.toString())?.toUtc();
  }

  static AppError _corrupt(String what) => AppError.transient(
    _corruptCode,
    'A stored friend duel $what row could not be read',
  );
}

/// A pick while the participations of one player are folded into it.
final class _Pick {
  _Pick({
    required this.homeGoals,
    required this.awayGoals,
    required this.isDouble,
    required this.points,
    required this.exact,
  });

  final int homeGoals;
  final int awayGoals;
  final bool isDouble;
  int? points;
  bool exact;

  H2hFixturePick toPick() => H2hFixturePick(
    homeGoals: homeGoals,
    awayGoals: awayGoals,
    isDouble: isDouble,
    points: points,
    exact: exact,
  );
}
