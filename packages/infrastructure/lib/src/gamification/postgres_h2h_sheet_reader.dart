import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/h2h_round_status_cache.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for [H2hSheetReader] (migration 0100).
///
/// **A round's fixtures** are its frozen list (`h2h_round_fixtures`) less
/// every fixture that no longer belongs to the round's day, was hidden, or
/// is a test fixture: those are void for both sides. A locked round with no
/// fixture left is void altogether.
///
/// **The result deadline** (script 163, 2026-10-28): a fixture whose result
/// was not recorded by the end of the Riyadh day AFTER the round's day is
/// void for both sides too -- a match postponed without a new date (Al-Nassr
/// - Al-Wasl, round 18 of October 2026) kept its kickoff on the round's day
/// and held the round live for ever. Until the deadline the fixture counts
/// and the round waits; after it the round is judged on what was played. A
/// result recorded after the deadline (`fixture_results.created_at`, which a
/// correction never moves) still scores the monthly board, never the round,
/// so a settled round never changes.
///
/// **A round's points** for a member are the stored scores of those
/// fixtures (the double included), over every participation the member
/// holds -- the reading the weekly league used. A round is SETTLED when each
/// of its fixtures has a result and no score of it is still pending.
///
/// **A round's last kickoff** is the latest kickoff among those fixtures:
/// once it has passed, no pick of the round can change and its opponents
/// are named. **The group's order of the turns** is its 0184 row
/// (`h2h_league_turns`); a group without one reads an empty order.
///
/// **A seat swap** (migration 0189) changes a seat's holder from its round
/// on: [membersSql] reads every holder with his rounds, and [scoresSql]
/// reads every player who held a seat of the group.
///
/// Four statements, each one round trip; suspended members are left out,
/// so their seat plays the group average.
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2).
final class PostgresH2hSheetReader implements H2hSheetReader, H2hOutcomeReader {
  /// Creates the reader over [_connection].
  const PostgresH2hSheetReader(
    this._connection, {
    H2hRoundStatusCache? roundStatus,
  }) : _roundStatus = roundStatus;

  final PostgresConnection _connection;

  /// Shares a month's round status between its groups; null reads it
  /// every time (the jobs).
  final H2hRoundStatusCache? _roundStatus;

  /// Each seat's holders (NK183, migration 0189): the draw's member from
  /// round 1, then whoever a seat swap put in it from the swap's round; a
  /// holder's last round is the round before the next one's. A suspended
  /// holder is left out, so his seat plays the group average in his rounds.
  ///
  /// NK277 (migration 0213): a waiting group plays from the round it
  /// started from, and none before it starts (round 20, after the month's
  /// last: `H2hLeaguePolicy.waitingFromRound`). Any other group is read as
  /// before.
  ///
  /// NK278 (migration 0214): a waiting group's seats are read at their
  /// holders now (`h2h_waiting_holders`: a filler who left is gone, a new or
  /// returning player on a seat he left is in). A seat left for absence is
  /// vacant from its round (no holder: the null row ends the last holder's
  /// rounds) until a fill puts a player of the waiting list in it.
  ///
  /// NK388 (migration 0229): a late seat in a group that plays is held
  /// from its round; a seat row with a late seat is read from it.
  static const String membersSql = '''
WITH seats AS (
  SELECT m.user_id, m.slot, m.joined_at, 1 AS from_round
  FROM gamification.h2h_league_members m
  WHERE m.league_id = @league_id::uuid
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_waiting_groups w0
      WHERE w0.league_id = m.league_id
    )
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_late_seats ls0
      WHERE ls0.league_id = m.league_id
        AND ls0.user_id = m.user_id
        AND ls0.slot = m.slot
    )
  UNION ALL
  SELECT ls.user_id, ls.slot, ls.created_at, ls.from_round
  FROM gamification.h2h_late_seats ls
  WHERE ls.league_id = @league_id::uuid
  UNION ALL
  SELECT h.user_id, h.slot, h.held_at, 1
  FROM gamification.h2h_waiting_groups w1
  CROSS JOIN LATERAL gamification.h2h_waiting_holders(w1.league_id) h
  WHERE w1.league_id = @league_id::uuid
  UNION ALL
  SELECT mv.in_user, mv.elite_slot, mv.created_at, mv.from_round
  FROM gamification.h2h_seat_moves mv
  WHERE mv.elite_league_id = @league_id::uuid
  UNION ALL
  SELECT mv.out_user, mv.extra_slot, mv.created_at, mv.from_round
  FROM gamification.h2h_seat_moves mv
  WHERE mv.extra_league_id = @league_id::uuid
  UNION ALL
  SELECT NULL::uuid, v.slot, v.created_at, v.from_round
  FROM gamification.h2h_seat_vacancies v
  WHERE v.league_id = @league_id::uuid
  UNION ALL
  SELECT f.in_user, v.slot, f.created_at, f.from_round
  FROM gamification.h2h_vacancy_fills f
  JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
  WHERE v.league_id = @league_id::uuid
  UNION ALL
  SELECT rm.in_user, rm.slot, rm.created_at, rm.from_round
  FROM gamification.h2h_reserve_moves rm
  WHERE rm.league_id = @league_id::uuid
  UNION ALL
  SELECT rm.out_user, rm.landing_slot, rm.created_at, rm.from_round
  FROM gamification.h2h_reserve_moves rm
  WHERE rm.landing_league_id = @league_id::uuid
),
held AS (
  SELECT s.user_id, s.slot, s.joined_at, s.from_round,
         lead(s.from_round) OVER (
           PARTITION BY s.slot ORDER BY s.from_round, s.joined_at
         ) - 1 AS until_round
  FROM seats s
),
gate AS (
  SELECT CASE WHEN w.league_id IS NULL THEN 1
              ELSE COALESCE(gs.from_round, 20)
         END AS first_round
  FROM (SELECT @league_id::uuid AS league_id) g
  LEFT JOIN gamification.h2h_waiting_groups w ON w.league_id = g.league_id
  LEFT JOIN gamification.h2h_group_starts gs ON gs.league_id = g.league_id
)
SELECT h.user_id::text AS user_id,
       h.slot          AS slot,
       h.joined_at     AS joined_at,
       GREATEST(h.from_round, gate.first_round) AS from_round,
       h.until_round   AS until_round,
       CASE WHEN h.until_round IS NULL THEN COALESCE((
         SELECT sum(op.points)
         FROM gamification.h2h_owner_points op
         JOIN gamification.h2h_leagues ol ON ol.month_start = op.month_start
         WHERE ol.id = @league_id::uuid AND op.user_id = h.user_id
       ), 0)::integer ELSE 0 END AS bonus_points
FROM held h
CROSS JOIN gate
JOIN identity.users u ON u.id = h.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
ORDER BY h.slot, h.from_round
''';

  /// One row per player (egr09): his rounds travel as
  /// `round:points:exact:predicted`, comma separated, so his id crosses the
  /// wire once instead of once per round.
  static const String scoresSql = '''
WITH members AS (
  SELECT x.user_id
  FROM (
    SELECT m.user_id
    FROM gamification.h2h_league_members m
    WHERE m.league_id = @league_id::uuid
    UNION
    SELECT mv.in_user
    FROM gamification.h2h_seat_moves mv
    WHERE mv.elite_league_id = @league_id::uuid
    UNION
    SELECT mv.out_user
    FROM gamification.h2h_seat_moves mv
    WHERE mv.extra_league_id = @league_id::uuid
    UNION
    SELECT ws.user_id
    FROM gamification.h2h_waiting_seats ws
    WHERE ws.league_id = @league_id::uuid
    UNION
    SELECT f.in_user
    FROM gamification.h2h_vacancy_fills f
    JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
    WHERE v.league_id = @league_id::uuid
    UNION
    SELECT ls.user_id
    FROM gamification.h2h_late_seats ls
    WHERE ls.league_id = @league_id::uuid
    UNION
    SELECT rm.in_user
    FROM gamification.h2h_reserve_moves rm
    WHERE rm.league_id = @league_id::uuid
    UNION
    SELECT rm.out_user
    FROM gamification.h2h_reserve_moves rm
    WHERE rm.landing_league_id = @league_id::uuid
  ) x
  JOIN identity.users u ON u.id = x.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
),
rounds AS (
  SELECT r.id, r.round_no, r.day
  FROM gamification.h2h_leagues l
  JOIN gamification.h2h_rounds r ON r.month_start = l.month_start
  JOIN gamification.h2h_round_locks k ON k.round_id = r.id
  WHERE l.id = @league_id::uuid
),
valid AS (
  SELECT rd.round_no, rf.fixture_id
  FROM rounds rd
  JOIN gamification.h2h_round_fixtures rf ON rf.round_id = rd.id
  JOIN competition.fixture_schedules fs ON fs.fixture_id = rf.fixture_id
  LEFT JOIN scoring.fixture_results rr ON rr.fixture_id = rf.fixture_id
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = rd.day
    AND (rr.created_at < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh')
         OR now() < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh'))
),
per_round AS (
  SELECT mb.user_id,
         v.round_no,
         COALESCE(sum(s.points), 0)::integer AS points,
         count(s.fixture_id) FILTER (
           WHERE s.grade = 'exact_scoreline')::integer AS exact_count,
         count(fp.id)::integer AS predicted_count
  FROM members mb
  JOIN competition.participants p ON p.user_id = mb.user_id
  JOIN competition.season_fixtures sf ON sf.season_id = p.season_id
  JOIN valid v ON v.fixture_id = sf.fixture_id
  LEFT JOIN prediction.fixture_predictions fp
    ON fp.fixture_id = v.fixture_id AND fp.participant_id = p.id
  LEFT JOIN scoring.fixture_scores s
    ON s.fixture_id = v.fixture_id AND s.participant_id = p.id
  GROUP BY mb.user_id, v.round_no
  HAVING count(fp.id) > 0
)
SELECT pr.user_id::text AS user_id,
       string_agg(
         concat_ws(':', pr.round_no, pr.points,
                   pr.exact_count, pr.predicted_count),
         ',' ORDER BY pr.round_no
       ) AS rounds
FROM per_round pr
GROUP BY pr.user_id
''';

  static const String roundStatusSql = '''
WITH rounds AS (
  SELECT r.id, r.round_no, r.day
  FROM gamification.h2h_leagues l
  JOIN gamification.h2h_rounds r ON r.month_start = l.month_start
  JOIN gamification.h2h_round_locks k ON k.round_id = r.id
  WHERE l.id = @league_id::uuid
),
valid AS (
  SELECT rd.round_no, rf.fixture_id, fs.kickoff_at
  FROM rounds rd
  JOIN gamification.h2h_round_fixtures rf ON rf.round_id = rd.id
  JOIN competition.fixture_schedules fs ON fs.fixture_id = rf.fixture_id
  LEFT JOIN scoring.fixture_results rr ON rr.fixture_id = rf.fixture_id
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date = rd.day
    AND (rr.created_at < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh')
         OR now() < ((rd.day + 2)::timestamp AT TIME ZONE 'Asia/Riyadh'))
)
SELECT rd.round_no                      AS round_no,
       count(v.fixture_id)::integer     AS fixtures,
       count(v.fixture_id) FILTER (
         WHERE res.fixture_id IS NOT NULL
           AND NOT EXISTS (
             SELECT 1 FROM scoring.fixture_scores sp
             WHERE sp.fixture_id = v.fixture_id
               AND sp.grade = 'pending'
           ))::integer                  AS settled,
       max(v.kickoff_at)                AS last_kickoff
FROM rounds rd
LEFT JOIN valid v ON v.round_no = rd.round_no
LEFT JOIN scoring.fixture_results res ON res.fixture_id = v.fixture_id
GROUP BY rd.round_no
ORDER BY rd.round_no
''';

  /// The group's secret order of the turns (0184), as `1,2,...` text: no row
  /// for a group without one.
  static const String turnsSql = '''
SELECT array_to_string(t.turns, ',') AS turns
FROM gamification.h2h_league_turns t
WHERE t.league_id = @league_id::uuid
''';

  /// NK275: the right outcomes (the wrong score) a player called on the
  /// fixtures of the month's locked rounds, each fixture once.
  static const String outcomesSql = '''
SELECT p.user_id::text                        AS user_id,
       count(DISTINCT rf.fixture_id)::integer AS outcomes
FROM gamification.h2h_rounds r
JOIN gamification.h2h_round_locks k ON k.round_id = r.id
JOIN gamification.h2h_round_fixtures rf ON rf.round_id = r.id
JOIN scoring.fixture_scores s
  ON s.fixture_id = rf.fixture_id AND s.grade = 'correct_outcome'
JOIN competition.participants p ON p.id = s.participant_id
WHERE r.month_start = @month::date
GROUP BY p.user_id
ORDER BY p.user_id
''';

  static const String activeDaysSql = '''
WITH fx AS (
  SELECT DISTINCT sf.season_id, fs.fixture_id,
         (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date AS d
  FROM competition.season_fixtures sf
  JOIN competition.fixture_schedules fs ON fs.fixture_id = sf.fixture_id
  WHERE fs.hidden_at IS NULL
    AND NOT fs.is_test
    AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date >= @month::date
    AND (fs.kickoff_at AT TIME ZONE 'Asia/Riyadh')::date
        < (@month::date + interval '1 month')::date
)
SELECT p.user_id::text           AS user_id,
       count(DISTINCT fx.d)::integer AS active_days
FROM competition.participants p
JOIN fx ON fx.season_id = p.season_id
JOIN prediction.fixture_predictions fp
  ON fp.fixture_id = fx.fixture_id AND fp.participant_id = p.id
GROUP BY p.user_id
''';

  @override
  Future<Result<H2hGroupSheet>> sheetOf({
    required H2hLeagueId leagueId,
    required List<H2hRound> rounds,
  }) async {
    final parameters = <String, Object?>{'league_id': leagueId.value};

    final membersResult = await _connection.query(
      membersSql,
      parameters: parameters,
    );
    if (membersResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(membersResult.error);
    }
    final members = <H2hMember>[];
    for (final row in (membersResult as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final slot = _int(row['slot']);
      final joinedAt = _timestamp(row['joined_at']);
      final fromRound = row['from_round'] == null ? 1 : _int(row['from_round']);
      final untilRaw = row['until_round'];
      final untilRound = untilRaw == null ? null : _int(untilRaw);
      if (user is Err<UserId> ||
          slot == null ||
          joinedAt == null ||
          fromRound == null ||
          (untilRaw != null && untilRound == null)) {
        return Result.err(_corrupt('member'));
      }
      members.add(
        H2hMember(
          userId: (user as Ok<UserId>).value,
          slot: slot,
          joinedAt: joinedAt,
          fromRound: fromRound,
          untilRound: untilRound,
          bonusPoints: _int(row['bonus_points']) ?? 0,
        ),
      );
    }

    final scoresResult = await _connection.query(
      scoresSql,
      parameters: parameters,
    );
    if (scoresResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(scoresResult.error);
    }
    // egr09: one row per player, his rounds packed.
    final scores = <H2hRoundScore>[];
    for (final row in (scoresResult as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final packed = row['rounds']?.toString();
      if (user is Err<UserId> || packed == null) {
        return Result.err(_corrupt('score'));
      }
      for (final part in packed.split(',')) {
        final values = [for (final v in part.split(':')) int.tryParse(v)];
        if (values case [
          final int round,
          final int points,
          final int exact,
          final int predicted,
        ]) {
          scores.add(
            H2hRoundScore(
              userId: (user as Ok<UserId>).value,
              round: round,
              points: points,
              exactCount: exact,
              predictedCount: predicted,
            ),
          );
        } else {
          return Result.err(_corrupt('score'));
        }
      }
    }
    // The order the rows had before: by round, then by player.
    scores.sort((a, b) {
      final byRound = a.round.compareTo(b.round);
      return byRound != 0 ? byRound : a.userId.value.compareTo(b.userId.value);
    });

    Future<Result<List<Map<String, dynamic>>>> readStatus() =>
        _connection.query(roundStatusSql, parameters: parameters);
    final statusResult =
        await (_roundStatus?.of(rounds, readStatus) ?? readStatus());
    if (statusResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(statusResult.error);
    }
    final settled = <int>{};
    final voided = <int>{};
    final lastKickoffs = <int, DateTime>{};
    for (final row in (statusResult as Ok<List<Map<String, dynamic>>>).value) {
      final round = _int(row['round_no']);
      final fixtures = _int(row['fixtures']);
      final done = _int(row['settled']);
      if (round == null || fixtures == null || done == null) {
        return Result.err(_corrupt('round'));
      }
      if (fixtures == 0) {
        voided.add(round);
      } else if (done == fixtures) {
        settled.add(round);
      }
      final last = row['last_kickoff'];
      if (last != null) {
        final kickoff = _timestamp(last);
        if (kickoff == null) {
          return Result.err(_corrupt('round'));
        }
        lastKickoffs[round] = kickoff;
      }
    }

    final turnsResult = await _connection.query(
      turnsSql,
      parameters: parameters,
    );
    if (turnsResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(turnsResult.error);
    }
    final turns = <int>[];
    for (final row in (turnsResult as Ok<List<Map<String, dynamic>>>).value) {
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

    return Result.ok(
      H2hGroupSheet(
        members: List<H2hMember>.unmodifiable(members),
        scores: List<H2hRoundScore>.unmodifiable(scores),
        settledRounds: Set<int>.unmodifiable(settled),
        voidRounds: Set<int>.unmodifiable(voided),
        turns: List<int>.unmodifiable(turns),
        lastKickoffs: Map<int, DateTime>.unmodifiable(lastKickoffs),
      ),
    );
  }

  @override
  Future<Result<Map<UserId, int>>> outcomesOf(DateTime monthStart) async {
    final result = await _connection.query(
      outcomesSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final counts = <UserId, int>{};
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final count = _int(row['outcomes']);
      if (user is Err<UserId> || count == null) {
        return Result.err(_corrupt('outcomes'));
      }
      counts[(user as Ok<UserId>).value] = count;
    }
    return Result.ok(Map<UserId, int>.unmodifiable(counts));
  }

  @override
  Future<Result<Map<UserId, int>>> activeDaysOf(DateTime monthStart) async {
    final result = await _connection.query(
      activeDaysSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final days = <UserId, int>{};
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final count = _int(row['active_days']);
      if (user is Err<UserId> || count == null) {
        return Result.err(_corrupt('activity'));
      }
      days[(user as Ok<UserId>).value] = count;
    }
    return Result.ok(Map<UserId, int>.unmodifiable(days));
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

  static String _isoDay(DateTime day) {
    final d = DateTime.utc(day.year, day.month, day.day);
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static AppError _corrupt(String what) => AppError.transient(
    'gamification.h2h_row_corrupt',
    'A stored head-to-head $what row could not be read',
  );
}
