import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for [FriendDuelSheetReader] (fdl13).
///
/// **The room's rounds** come from one expression ([roomRoundsCte]), so the
/// rounds, the scores and the finalists never disagree: the rooms' own days
/// (0258), apart from the head-to-head league, whose first fixture kicked off
/// after the room's approval while the room was not suspended. A day is a
/// round when it has `FriendDuelPolicy.roundFixtures` fixtures or more. A locked round
/// keeps its number even when all its fixtures are cancelled later (owner,
/// 2026-12-12): it gives no one a point. In an individual room the first
/// `size - 1` of them are the round-robin and the final is the next one that
/// still has a fixture. A team room numbers every one of them with no limit,
/// because its knockout plays its legs on them (tlg05c).
///
/// **A round is locked** from its day's first kickoff. A kept day
/// (`friend_duel_days`) plays its frozen list; a day not kept yet plays its
/// schedule. Either counts less the hidden, test, moved and past-deadline
/// fixtures.
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2). It reads only.
final class PostgresFriendDuelSheetReader implements FriendDuelSheetReader {
  /// Creates the reader over [_connection].
  const PostgresFriendDuelSheetReader(this._connection);

  final PostgresConnection _connection;

  /// The room, its counted fixtures (`room_fixtures`) and its rounds
  /// (`room_rounds`). `room.size` is the seats of the circle: the players of
  /// an individual room, the teams of a team room (tmd08). `room.knockout`
  /// marks a team room, whose rounds have no limit (NKtlg05c).
  static const String roomRoundsCte =
      '''
WITH room AS (
  SELECT d.id,
         CASE WHEN d.mode = 'teams' THEN d.size / d.team_size
              ELSE d.size END::integer AS size,
         d.mode = 'teams' AS knockout,
         d.approved_at
  FROM gamification.friend_duels d
  WHERE d.id = @duel_id::uuid AND d.approved_at IS NOT NULL
),
scheduled AS (
  SELECT (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date AS day,
         fs.fixture_id, fs.kickoff_at
  FROM room
  JOIN competition.fixture_schedules fs
    ON (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date
       >= (room.approved_at AT TIME ZONE 'Asia/Riyadh')::date
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND EXISTS (
      SELECT 1 FROM competition.season_fixtures sf
      WHERE sf.fixture_id = fs.fixture_id
    )
),
days AS (
  SELECT k.day, TRUE AS kept, TRUE AS locked, k.locked_at
  FROM room
  JOIN gamification.friend_duel_days k
    ON k.day >= (room.approved_at AT TIME ZONE 'Asia/Riyadh')::date
  UNION ALL
  SELECT s.day, FALSE, min(s.kickoff_at) <= now(), NULL::timestamptz
  FROM scheduled s
  CROSS JOIN gamification.friend_duel_calendar c
  WHERE NOT EXISTS (
    SELECT 1 FROM gamification.friend_duel_days k WHERE k.day = s.day
  )
  GROUP BY s.day, c.started_at
  HAVING count(*) >= ${FriendDuelPolicy.roundFixtures}
     AND min(s.kickoff_at) > c.started_at
),
listed AS (
  SELECT d.day, d.kept, d.locked, f.fixture_id
  FROM days d
  JOIN gamification.friend_duel_day_fixtures f ON f.day = d.day
  WHERE d.kept
  UNION ALL
  SELECT d.day, d.kept, d.locked, s.fixture_id
  FROM days d
  JOIN scheduled s ON s.day = d.day
  WHERE NOT d.kept
),
valid AS (
  SELECT l.day, l.kept, l.locked, l.fixture_id, fs.kickoff_at
  FROM listed l
  JOIN competition.fixture_schedules fs ON fs.fixture_id = l.fixture_id
  LEFT JOIN scoring.fixture_results rr ON rr.fixture_id = l.fixture_id
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = l.day
    AND (rr.created_at < ((l.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh')
         OR now() < ((l.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh'))
),
frozen AS (
  SELECT d.day,
         COALESCE(
           min(fs.kickoff_at) FILTER (
             WHERE (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = d.day),
           LEAST(min(fs.kickoff_at), d.locked_at)) AS first_kickoff
  FROM days d
  JOIN gamification.friend_duel_day_fixtures rf ON rf.day = d.day
  JOIN competition.fixture_schedules fs ON fs.fixture_id = rf.fixture_id
  WHERE d.kept
  GROUP BY d.day, d.locked_at
),
candidates AS (
  SELECT f.day, TRUE AS kept, TRUE AS locked, f.first_kickoff,
         EXISTS (
           SELECT 1 FROM valid v WHERE v.day = f.day
         ) AS playable
  FROM frozen f
  UNION ALL
  SELECT v.day, FALSE, v.locked, min(v.kickoff_at), TRUE
  FROM valid v
  WHERE NOT v.kept
  GROUP BY v.day, v.locked
),
numbered AS (
  SELECT f.day, f.kept, f.locked, f.first_kickoff, f.playable,
         row_number() OVER (ORDER BY f.day)::integer AS round_no
  FROM candidates f
  CROSS JOIN room
  WHERE f.first_kickoff > room.approved_at
    AND NOT EXISTS (
      SELECT 1 FROM gamification.friend_duel_actions s
      WHERE s.duel_id = room.id
        AND s.action = 'suspended'
        AND s.occurred_at <= f.first_kickoff
        AND NOT EXISTS (
          SELECT 1 FROM gamification.friend_duel_actions u
          WHERE u.duel_id = s.duel_id
            AND u.action = 'resumed'
            AND u.id > s.id
            AND u.occurred_at <= f.first_kickoff
        )
    )
),
room_rounds AS (
  SELECT n.round_no, n.day, n.kept, n.locked, n.first_kickoff
  FROM numbered n
  CROSS JOIN room
  WHERE room.knockout OR n.round_no < room.size
  UNION ALL
  (SELECT room.size, n.day, n.kept, n.locked, n.first_kickoff
   FROM numbered n
   CROSS JOIN room
   WHERE NOT room.knockout AND n.round_no >= room.size AND n.playable
   ORDER BY n.day
   LIMIT 1)
),
room_fixtures AS (
  SELECT rr.round_no, rr.locked, v.fixture_id, v.kickoff_at
  FROM room_rounds rr
  JOIN valid v ON v.day = rr.day
)
''';

  /// The drawn seats. A suspended account keeps its seat.
  static const String membersSql = '''
SELECT m.user_id::text AS user_id, m.slot::integer AS slot, m.joined_at
FROM gamification.friend_duel_members m
WHERE m.duel_id = @duel_id::uuid AND m.slot IS NOT NULL
ORDER BY m.slot
''';

  /// The room's secret order of the turns (0236), as `1,2,...` text.
  static const String turnsSql = '''
SELECT array_to_string(d.turns, ',') AS turns
FROM gamification.friend_duels d
WHERE d.id = @duel_id::uuid
''';

  /// Each room round, with how many of its fixtures are fully scored: a
  /// result, no score still pending, and a stored score for every prediction
  /// of the room's players (the result is written before the scores).
  static const String roundsSql =
      '''
$roomRoundsCte
SELECT rr.round_no,
       to_char(rr.day, 'YYYY-MM-DD')  AS day,
       rr.locked,
       rr.first_kickoff,
       count(v.fixture_id)::integer   AS fixtures,
       count(v.fixture_id) FILTER (
         WHERE res.fixture_id IS NOT NULL
           AND NOT EXISTS (
             SELECT 1 FROM scoring.fixture_scores sp
             WHERE sp.fixture_id = v.fixture_id
               AND sp.grade = 'pending'
           )
           AND NOT EXISTS (
             SELECT 1
             FROM gamification.friend_duel_members m
             JOIN competition.participants p ON p.user_id = m.user_id
             JOIN prediction.fixture_predictions fp
               ON fp.participant_id = p.id AND fp.fixture_id = v.fixture_id
             WHERE m.duel_id = @duel_id::uuid
               AND NOT EXISTS (
                 SELECT 1 FROM scoring.fixture_scores sm
                 WHERE sm.fixture_id = fp.fixture_id
                   AND sm.participant_id = fp.participant_id
               )
           ))::integer                AS settled
FROM room_rounds rr
LEFT JOIN room_fixtures v ON v.round_no = rr.round_no
LEFT JOIN scoring.fixture_results res ON res.fixture_id = v.fixture_id
GROUP BY rr.round_no, rr.day, rr.locked, rr.first_kickoff
ORDER BY rr.round_no
''';

  /// Each player's stored points in each locked round.
  static const String scoresSql =
      '''
$roomRoundsCte
SELECT m.user_id::text                      AS user_id,
       v.round_no,
       COALESCE(sum(s.points), 0)::integer  AS points,
       count(s.fixture_id) FILTER (
         WHERE s.grade = 'exact_scoreline')::integer AS exact_count,
       count(fp.id)::integer                AS predicted_count
FROM gamification.friend_duel_members m
JOIN competition.participants p ON p.user_id = m.user_id
JOIN competition.season_fixtures sf ON sf.season_id = p.season_id
JOIN room_fixtures v ON v.fixture_id = sf.fixture_id AND v.locked
LEFT JOIN prediction.fixture_predictions fp
  ON fp.fixture_id = v.fixture_id AND fp.participant_id = p.id
LEFT JOIN scoring.fixture_scores s
  ON s.fixture_id = v.fixture_id AND s.participant_id = p.id
WHERE m.duel_id = @duel_id::uuid
GROUP BY m.user_id, v.round_no
HAVING count(fp.id) > 0
ORDER BY v.round_no, m.user_id
''';

  /// The finalists' figures. The month is the season, covering the final's
  /// first kickoff, of the final's earliest fixture; its places follow the
  /// monthly board (`FixtureLeaderboard`).
  static const String finalistsSql =
      '''
$roomRoundsCte,
players AS (
  SELECT unnest(@user_ids::uuid[]) AS user_id
),
final_round AS (
  SELECT rr.round_no, rr.first_kickoff
  FROM room_rounds rr
  JOIN room ON rr.round_no = room.size
),
month_season AS (
  SELECT se.id
  FROM final_round fr
  JOIN room_fixtures v ON v.round_no = fr.round_no
  JOIN competition.season_fixtures sf ON sf.fixture_id = v.fixture_id
  JOIN competition.seasons se
    ON se.id = sf.season_id
   AND se.start_at <= fr.first_kickoff
   AND se.end_at > fr.first_kickoff
  ORDER BY v.kickoff_at, se.start_at, se.id
  LIMIT 1
),
board AS (
  SELECT p.user_id,
         rank() OVER (
           ORDER BY f.total_points DESC, f.exact_count DESC,
                    f.outcome_count DESC, f.decided_count DESC,
                    u.created_at
         )::integer AS place
  FROM leaderboard.season_fixture_standings f
  JOIN competition.participants p ON p.id = f.participant_id
  JOIN identity.users u ON u.id = p.user_id
  WHERE f.season_id = (SELECT ms.id FROM month_season ms)
),
played AS (
  SELECT pl.user_id, v.round_no, v.fixture_id,
         fp.id AS prediction_id, s.points, s.grade
  FROM players pl
  JOIN competition.participants p ON p.user_id = pl.user_id
  JOIN competition.season_fixtures sf ON sf.season_id = p.season_id
  JOIN room_fixtures v ON v.fixture_id = sf.fixture_id AND v.locked
  LEFT JOIN prediction.fixture_predictions fp
    ON fp.fixture_id = v.fixture_id AND fp.participant_id = p.id
  LEFT JOIN scoring.fixture_scores s
    ON s.fixture_id = v.fixture_id AND s.participant_id = p.id
)
SELECT pl.user_id::text AS user_id,
       COALESCE(sum(pd.points) FILTER (
         WHERE pd.round_no = room.size), 0)::integer AS final_points,
       count(pd.prediction_id) FILTER (
         WHERE pd.round_no = room.size)::integer     AS final_predicted,
       count(DISTINCT pd.fixture_id) FILTER (
         WHERE pd.grade IN ('exact_scoreline', 'correct_outcome')
       )::integer                                    AS room_correct,
       b.place                                       AS monthly_rank,
       (SELECT count(*) FROM final_round)::integer   AS final_rounds
FROM players pl
CROSS JOIN room
LEFT JOIN played pd ON pd.user_id = pl.user_id
LEFT JOIN board b ON b.user_id = pl.user_id
GROUP BY pl.user_id, b.place
ORDER BY pl.user_id
''';

  static const AppError _finalRoundMissing = AppError.invariant(
    'friend_duel.final_round_missing',
    'The room has no public round for its final yet',
  );

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async {
    final parameters = <String, Object?>{'duel_id': duel.id.value};

    final memberRows = await _connection.query(
      membersSql,
      parameters: parameters,
    );
    if (memberRows is Err<List<Map<String, dynamic>>>) {
      return Result.err(memberRows.error);
    }
    final members = <H2hMember>[];
    for (final row in (memberRows as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final slot = _int(row['slot']);
      final joinedAt = _timestamp(row['joined_at']);
      if (user is Err<UserId> || slot == null || joinedAt == null) {
        return Result.err(_corrupt('member'));
      }
      members.add(
        H2hMember(
          userId: (user as Ok<UserId>).value,
          slot: slot,
          joinedAt: joinedAt,
        ),
      );
    }

    final turnRows = await _connection.query(turnsSql, parameters: parameters);
    if (turnRows is Err<List<Map<String, dynamic>>>) {
      return Result.err(turnRows.error);
    }
    final turns = <int>[];
    for (final row in (turnRows as Ok<List<Map<String, dynamic>>>).value) {
      final text = row['turns']?.toString();
      if (text == null || text.isEmpty) {
        continue;
      }
      for (final part in text.split(',')) {
        final turn = int.tryParse(part.trim());
        if (turn == null || turn < 1) {
          return Result.err(_corrupt('turn order'));
        }
        turns.add(turn);
      }
    }

    final roundRows = await _connection.query(
      roundsSql,
      parameters: parameters,
    );
    if (roundRows is Err<List<Map<String, dynamic>>>) {
      return Result.err(roundRows.error);
    }
    final rounds = <H2hRoundRef>[];
    final locked = <int>{};
    final settled = <int>{};
    final firstKickoffs = <int, DateTime>{};
    final fixtureCounts = <int, int>{};
    for (final row in (roundRows as Ok<List<Map<String, dynamic>>>).value) {
      final number = _int(row['round_no']);
      final day = DateTime.tryParse('${row['day']}T00:00:00Z');
      final isLocked = row['locked'];
      final kickoff = _timestamp(row['first_kickoff']);
      final fixtures = _int(row['fixtures']);
      final done = _int(row['settled']);
      if (number == null ||
          day == null ||
          isLocked is! bool ||
          kickoff == null ||
          fixtures == null ||
          done == null) {
        return Result.err(_corrupt('round'));
      }
      rounds.add(H2hRoundRef(number: number, day: day));
      fixtureCounts[number] = fixtures;
      if (!isLocked) {
        continue;
      }
      locked.add(number);
      firstKickoffs[number] = kickoff;
      // A locked round left with no fixture is settled with no points.
      if (done == fixtures) {
        settled.add(number);
      }
    }

    final scoreRows = await _connection.query(
      scoresSql,
      parameters: parameters,
    );
    if (scoreRows is Err<List<Map<String, dynamic>>>) {
      return Result.err(scoreRows.error);
    }
    final scores = <H2hRoundScore>[];
    for (final row in (scoreRows as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final round = _int(row['round_no']);
      final points = _int(row['points']);
      final exact = _int(row['exact_count']);
      final predicted = _int(row['predicted_count']);
      if (user is Err<UserId> ||
          round == null ||
          points == null ||
          exact == null ||
          predicted == null) {
        return Result.err(_corrupt('score'));
      }
      scores.add(
        H2hRoundScore(
          userId: (user as Ok<UserId>).value,
          round: round,
          points: points,
          exactCount: exact,
          predictedCount: predicted,
        ),
      );
    }

    return Result.ok(
      FriendDuelSheet(
        members: List<H2hMember>.unmodifiable(members),
        rounds: List<H2hRoundRef>.unmodifiable(rounds),
        lockedRounds: Set<int>.unmodifiable(locked),
        settledRounds: Set<int>.unmodifiable(settled),
        scores: List<H2hRoundScore>.unmodifiable(scores),
        turns: List<int>.unmodifiable(turns),
        firstKickoffs: Map<int, DateTime>.unmodifiable(firstKickoffs),
        fixtureCounts: Map<int, int>.unmodifiable(fixtureCounts),
      ),
    );
  }

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async {
    final result = await _connection.query(
      finalistsSql,
      parameters: {
        'duel_id': duel.id.value,
        'user_ids': [for (final player in players) player.value],
      },
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final finalists = <FriendDuelFinalist>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final points = _int(row['final_points']);
      final predicted = _int(row['final_predicted']);
      final correct = _int(row['room_correct']);
      final finalRounds = _int(row['final_rounds']);
      final rankRaw = row['monthly_rank'];
      final rank = rankRaw == null ? null : _int(rankRaw);
      if (user is Err<UserId> ||
          points == null ||
          predicted == null ||
          correct == null ||
          finalRounds == null ||
          (rankRaw != null && rank == null)) {
        return Result.err(_corrupt('finalist'));
      }
      if (finalRounds == 0) {
        return const Result.err(_finalRoundMissing);
      }
      finalists.add(
        FriendDuelFinalist(
          userId: (user as Ok<UserId>).value,
          finalPoints: points,
          finalPredicted: predicted,
          roomCorrect: correct,
          monthlyRank: rank,
        ),
      );
    }
    return Result.ok(List<FriendDuelFinalist>.unmodifiable(finalists));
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
    if (raw is DateTime) {
      return raw.toUtc();
    }
    return DateTime.tryParse(raw?.toString() ?? '')?.toUtc();
  }

  static AppError _corrupt(String what) => AppError.transient(
    'friend_duel.row_corrupt',
    'A stored friend duel $what row could not be read',
  );
}
