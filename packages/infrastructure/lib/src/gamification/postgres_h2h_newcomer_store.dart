import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_league_store.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_turn_keeper.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// Postgres adapter for [H2hNewcomerStore] (NK277, migration 0213; NK388,
/// migration 0229).
///
/// **Who is new** ([newcomersSql]): a prediction made since the month was
/// drawn, on a match of the month that is neither hidden nor a test match
/// (read by kickoff, so the kickoff index bounds it), by a player with no
/// seat in the month whose account is neither suspended nor hidden; and a
/// player who left his seat for absence and predicted since.
///
/// **Where** ([openSeatSql]): the oldest seat left for absence that nobody
/// holds, else the lowest free seat of the last extra group that plays.
/// **Seating** ([seatLate]) writes the late seat (`h2h_late_seats`, with
/// its round) and, on a seat never used before, the player's seat row
/// (`h2h_league_members`) in one transaction. **Opening** ([openGroup])
/// writes the group and its secret order of the turns
/// (`PostgresH2hTurnKeeper.ensureIn`, before any seat, as migration 0184
/// requires) in one transaction; it plays at once. The database's refusals
/// are returned as the invariant `h2h.newcomer_refused`, a freeze by the
/// owner as `h2h.newcomers_frozen`.
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2).
final class PostgresH2hNewcomerStore implements H2hNewcomerStore {
  /// Creates the store over an open [PostgresConnection].
  const PostgresH2hNewcomerStore(this._connection);

  final PostgresConnection _connection;

  /// The players who should join a month now, first prediction first.
  ///
  /// NK278 (migration 0214): and the players back from absence: one who
  /// left his seat this month joins again at his first real prediction
  /// made after he left; until then he holds no seat and is not counted.
  /// NK388 (migration 0229): a player who took a late seat is seated; one
  /// who took it after he left is back.
  static const String newcomersSql = '''
SELECT p.user_id::text AS user_id, min(fp.submitted_at) AS first_at
FROM gamification.h2h_months mo
JOIN competition.fixture_schedules fs
  ON fs.kickoff_at >= mo.drawn_at
JOIN prediction.fixture_predictions fp
  ON fp.fixture_id = fs.fixture_id AND fp.submitted_at >= mo.drawn_at
JOIN competition.participants p ON p.id = fp.participant_id
JOIN identity.users u
  ON u.id = p.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
WHERE mo.month_start = @month::date
  AND NOT mo.is_pilot
  AND fs.hidden_at IS NULL
  AND NOT fs.is_test
  -- NK448a: a reserve of the month is never seated.
  AND NOT EXISTS (
    SELECT 1 FROM gamification.h2h_reserves r
    WHERE r.month_start = mo.month_start AND r.user_id = p.user_id
  )
  AND NOT EXISTS (
    SELECT 1 FROM gamification.h2h_waiting_seats ws
    WHERE ws.month_start = mo.month_start AND ws.user_id = p.user_id
  )
  AND (
    (
      NOT EXISTS (
        SELECT 1 FROM gamification.h2h_league_members m
        WHERE m.month_start = mo.month_start AND m.user_id = p.user_id
      )
      AND NOT EXISTS (
        SELECT 1 FROM gamification.h2h_late_seats ls
        WHERE ls.month_start = mo.month_start AND ls.user_id = p.user_id
      )
    )
    OR EXISTS (
      SELECT 1 FROM gamification.h2h_seat_vacancies v
      WHERE v.month_start = mo.month_start
        AND v.out_user = p.user_id
        AND fp.submitted_at > v.created_at
        AND NOT EXISTS (
          SELECT 1 FROM gamification.h2h_late_seats ls
          WHERE ls.month_start = v.month_start
            AND ls.user_id = v.out_user
            AND ls.created_at > v.created_at
        )
    )
  )
GROUP BY p.user_id
ORDER BY min(fp.submitted_at), p.user_id
''';

  /// NK388: the seat `@user_id` takes next (migration 0229): a seat left
  /// for absence that nobody holds, the oldest first; else a seat nobody
  /// holds of the extra groups that play, the last group first, its lowest
  /// seat first. Never in a group he held a seat in this month. No row: no
  /// such seat is free.
  static const String openSeatSql = '''
WITH history AS (
  SELECT m.league_id
  FROM gamification.h2h_league_members m
  WHERE m.month_start = @month::date AND m.user_id = @user_id::uuid
  UNION
  SELECT ls.league_id
  FROM gamification.h2h_late_seats ls
  WHERE ls.month_start = @month::date AND ls.user_id = @user_id::uuid
  UNION
  SELECT unnest(ARRAY[mv.elite_league_id, mv.extra_league_id])
  FROM gamification.h2h_seat_moves mv
  WHERE mv.month_start = @month::date
    AND @user_id::uuid IN (mv.in_user, mv.out_user)
  UNION
  SELECT ws.league_id
  FROM gamification.h2h_waiting_seats ws
  WHERE ws.month_start = @month::date AND ws.user_id = @user_id::uuid
  UNION
  SELECT v.league_id
  FROM gamification.h2h_vacancy_fills f
  JOIN gamification.h2h_seat_vacancies v ON v.id = f.vacancy_id
  WHERE f.month_start = @month::date AND f.in_user = @user_id::uuid
  UNION
  SELECT rm.league_id
  FROM gamification.h2h_reserve_moves rm
  WHERE rm.month_start = @month::date
    AND @user_id::uuid IN (rm.in_user, rm.out_user)
  UNION
  SELECT rm.landing_league_id
  FROM gamification.h2h_reserve_moves rm
  WHERE rm.month_start = @month::date
    AND rm.out_user = @user_id::uuid
    AND rm.landing_league_id IS NOT NULL
),
playing AS (
  SELECT l.id, l.division, l.group_index, l.capacity
  FROM gamification.h2h_leagues l
  WHERE l.month_start = @month::date
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_waiting_groups w
      WHERE w.league_id = l.id
    )
    AND l.id NOT IN (SELECT h.league_id FROM history h)
),
seats AS (
  SELECT v.league_id, v.slot, 0 AS kind, v.created_at AS at,
         0 AS group_index
  FROM gamification.h2h_seat_vacancies v
  JOIN playing g ON g.id = v.league_id
  WHERE v.month_start = @month::date
  UNION ALL
  SELECT g.id, s.n::smallint, 1, NULL::timestamptz, g.group_index
  FROM playing g
  CROSS JOIN LATERAL generate_series(0, g.capacity - 1) AS s(n)
  WHERE g.division = 2
)
SELECT s.league_id::text AS league_id, s.slot AS slot
FROM seats s
WHERE gamification.h2h_seat_holder(s.league_id, s.slot::smallint) IS NULL
ORDER BY s.kind, s.at, s.group_index DESC, s.slot
LIMIT 1
''';

  /// Season plan (January 2027 on): the lowest free seat, of the first
  /// `@size`, of the last group past 16. No row: that group is full, or
  /// there is none.
  static const String lastGroupSeatSql = '''
WITH last AS (
  SELECT l.id, LEAST(l.capacity::integer, @size::integer) AS seats
  FROM gamification.h2h_leagues l
  WHERE l.month_start = @month::date
    AND l.division = 2
    AND l.group_index >= @first_lower::integer
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_waiting_groups w
      WHERE w.league_id = l.id
    )
  ORDER BY l.group_index DESC
  LIMIT 1
)
SELECT g.id::text AS league_id, s.n AS slot
FROM last g
CROSS JOIN LATERAL generate_series(0, g.seats - 1) AS s(n)
WHERE gamification.h2h_seat_holder(g.id, s.n::smallint) IS NULL
ORDER BY s.n
LIMIT 1
''';

  /// The group index the month's next extra group takes.
  static const String nextIndexSql = '''
SELECT COALESCE(max(l.group_index) + 1, 0)::integer AS next_index
FROM gamification.h2h_leagues l
WHERE l.month_start = @month::date
  AND l.division = 2
''';

  /// NK388: how a player takes seat `@slot`: back from absence
  /// (`is_return`: he left a seat this month), and whether the seat has a
  /// seat row already (`slot_used`).
  static const String lateKindSql = '''
SELECT EXISTS (
         SELECT 1 FROM gamification.h2h_seat_vacancies v
         WHERE v.month_start = @month::date AND v.out_user = @user_id::uuid
       ) AS is_return,
       EXISTS (
         SELECT 1 FROM gamification.h2h_league_members m
         WHERE m.league_id = @league_id::uuid AND m.slot = @slot::smallint
       ) AS slot_used
''';

  /// NK388: a late seat in a group that plays (migration 0229).
  static const String lateSeatSql = '''
INSERT INTO gamification.h2h_late_seats
  (id, month_start, league_id, slot, user_id, from_round, reason)
VALUES (gen_random_uuid(), @month::date, @league_id::uuid, @slot::smallint,
        @user_id::uuid, @from_round::smallint, @reason)
''';

  @override
  Future<Result<List<UserId>>> newcomersOf(DateTime monthStart) async {
    final result = await _connection.query(
      newcomersSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final users = <UserId>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      if (user is Err<UserId>) {
        return Result.err(_corrupt('newcomer'));
      }
      users.add((user as Ok<UserId>).value);
    }
    return Result.ok(List<UserId>.unmodifiable(users));
  }

  @override
  Future<Result<H2hOpenSeat?>> openSeatOf(
    DateTime monthStart,
    UserId userId,
  ) async {
    final plan = H2hSeasonPlan.appliesTo(monthStart);
    final result = await _connection.query(
      plan ? lastGroupSeatSql : openSeatSql,
      parameters: plan
          ? {
              'month': _isoDay(monthStart),
              'first_lower': H2hSeasonPlan.firstLowerIndex,
              'size': H2hSeasonPlan.groupSize,
            }
          : {'month': _isoDay(monthStart), 'user_id': userId.value},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return const Result.ok(null);
    }
    final id = H2hLeagueId.tryParse(rows.first['league_id']?.toString());
    final slot = _int(rows.first['slot']);
    if (id is Err<H2hLeagueId> || slot == null) {
      return Result.err(_corrupt('open seat'));
    }
    return Result.ok(
      H2hOpenSeat(leagueId: (id as Ok<H2hLeagueId>).value, slot: slot),
    );
  }

  @override
  Future<Result<int>> nextExtraIndexOf(DateTime monthStart) async {
    final result = await _connection.query(
      nextIndexSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    final next = rows.isEmpty ? 0 : _int(rows.first['next_index']) ?? 0;
    // Season plan: a new group is never one of the sixteen cup groups.
    if (H2hSeasonPlan.appliesTo(monthStart) &&
        next < H2hSeasonPlan.firstLowerIndex) {
      return const Result.ok(H2hSeasonPlan.firstLowerIndex);
    }
    return Result.ok(next);
  }

  @override
  Future<Result<void>> openGroup({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required int groupIndex,
  }) async {
    final month = _isoDay(monthStart);
    final result = await _connection.runInTransaction<void>((tx) async {
      final group = await tx.query(
        PostgresH2hLeagueStore.insertGroupSql,
        parameters: {
          'id': leagueId.value,
          'month': month,
          'division': H2hLeaguePolicy.extraDivision.level,
          'group_index': groupIndex,
          'capacity': H2hSeasonPlan.groupSizeOf(monthStart),
        },
      );
      if (group is Err<List<Map<String, dynamic>>>) {
        return Result.err(group.error);
      }
      final turns = await PostgresH2hTurnKeeper.ensureIn(tx, monthStart);
      if (turns is Err<int>) {
        return Result.err(turns.error);
      }
      return const Result.ok(null);
    });
    return switch (result) {
      Ok<void>() => const Result.ok(null),
      Err<void>(:final error) => Result.err(_refusal(error)),
    };
  }

  @override
  Future<Result<void>> seatLate({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required UserId userId,
    required int slot,
    required int fromRound,
  }) async {
    final month = _isoDay(monthStart);
    final result = await _connection.runInTransaction<void>((tx) async {
      final kind = await tx.query(
        lateKindSql,
        parameters: {
          'month': month,
          'user_id': userId.value,
          'league_id': leagueId.value,
          'slot': slot,
        },
      );
      if (kind is Err<List<Map<String, dynamic>>>) {
        return Result.err(kind.error);
      }
      final kindRows = (kind as Ok<List<Map<String, dynamic>>>).value;
      final returning =
          kindRows.isNotEmpty && kindRows.first['is_return'] == true;
      final slotUsed =
          kindRows.isNotEmpty && kindRows.first['slot_used'] == true;
      // The late seat first: its guard reads the seat and the player
      // before the seat row below exists.
      final late = await tx.query(
        lateSeatSql,
        parameters: {
          'month': month,
          'league_id': leagueId.value,
          'slot': slot,
          'user_id': userId.value,
          'from_round': fromRound,
          'reason': returning ? 'return' : 'newcomer',
        },
      );
      if (late is Err<List<Map<String, dynamic>>>) {
        return Result.err(late.error);
      }
      if (!returning && !slotUsed) {
        final member = await tx.query(
          PostgresH2hLeagueStore.insertSeatSql,
          parameters: {
            'league_id': leagueId.value,
            'month': month,
            'user_id': userId.value,
            'slot': slot,
          },
        );
        if (member is Err<List<Map<String, dynamic>>>) {
          return Result.err(member.error);
        }
      }
      return const Result.ok(null);
    });
    return switch (result) {
      Ok<void>() => const Result.ok(null),
      Err<void>(:final error) => Result.err(_refusal(error)),
    };
  }

  /// The database's refusals of 0100 and 0229: one invariant code for the
  /// job, and the owner's freeze its own.
  static AppError _refusal(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    final name = cause.constraintName ?? '';
    if (name == 'h2h_newcomers_frozen') {
      return const AppError.invariant(
        'h2h.newcomers_frozen',
        'New players are frozen by the owner',
      );
    }
    if (name.startsWith('h2h_')) {
      return AppError.invariant(
        'h2h.newcomer_refused',
        'The seat of a new player was refused: $name',
      );
    }
    return error;
  }

  static AppError _corrupt(String what) => AppError.transient(
    'gamification.h2h_row_corrupt',
    'A stored head-to-head $what row could not be read',
  );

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

  static String _isoDay(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
}
