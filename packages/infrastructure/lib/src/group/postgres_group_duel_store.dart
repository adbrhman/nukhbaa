import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

// NKsqd08d3
/// Postgres adapter for [GroupDuelStore] (sqd08d3; tables
/// `group.group_duel_cycles`, `group_duel_members`, `group_duel_days` and
/// `group_duel_pairs`, migration 0245; docs/handoff/two-leg-duels-plan.md,
/// section 6b).
///
/// [stateOf] reads the newest cycle with its roster in two statements (one
/// when the group has played nothing). [writeDay] writes a day in ONE
/// transaction: the group's row is locked first, then the new cycle and its
/// roster when the day opens one, then the day, then its pairs. The pairs are
/// written in the same transaction as their day on purpose: the guard of 0245
/// only accepts a pair whose day was closed at the transaction's own `now()`.
///
/// The guards of 0245 are the last word. A write that another run got to first
/// or that is not the next day of the group is `group_duel.day_exists`; any
/// other refusal of the database is `group_duel.write_refused`; an outage stays
/// transient. Never throws; binds every value through a `@named` parameter.
final class PostgresGroupDuelStore implements GroupDuelStore {
  /// Creates the store over [_connection].
  const PostgresGroupDuelStore(this._connection);

  final PostgresConnection _connection;

  /// The newest cycle of the group, with the number of its settled days and
  /// the newest day written for the group.
  static const String stateSql = '''
SELECT
  c.id::text AS id,
  c.cycle_no::text AS cycle_no,
  c.starts_on::text AS starts_on,
  (
    SELECT count(*)
    FROM "group".group_duel_days d
    WHERE d.cycle_id = c.id AND d.status = 'settled'
  )::text AS settled_days,
  (
    SELECT max(d.day)
    FROM "group".group_duel_days d
    WHERE d.group_id = c.group_id
  )::text AS last_day
FROM "group".group_duel_cycles c
WHERE c.group_id = @group_id::uuid
ORDER BY c.cycle_no DESC
LIMIT 1
''';

  /// The roster frozen when the first day of the cycle was written.
  static const String rosterSql = '''
SELECT
  m.user_id::text AS user_id
FROM "group".group_duel_members m
WHERE m.cycle_id = @cycle_id::uuid
ORDER BY m.user_id
''';

  /// The group's row, locked until the transaction ends, so two runs cannot
  /// write the same day.
  static const String lockSql = '''
SELECT g.id::text AS id
FROM "group".groups g
WHERE g.id = @group_id::uuid
FOR UPDATE
''';

  /// A new cycle, written with its first day.
  static const String cycleInsertSql = '''
INSERT INTO "group".group_duel_cycles (id, group_id, cycle_no, starts_on)
VALUES (@id::uuid, @group_id::uuid, @cycle_no::int, @starts_on::date)
''';

  /// The roster of a new cycle, in one statement however many members.
  static const String membersInsertSql = '''
INSERT INTO "group".group_duel_members (cycle_id, user_id)
SELECT @cycle_id::uuid, m.user_id
FROM unnest(string_to_array(@user_ids::text, ',')::uuid[]) AS m(user_id)
''';

  /// The day; `closed_at` is left to its default, the transaction's `now()`.
  static const String dayInsertSql = '''
INSERT INTO "group".group_duel_days
  (id, group_id, cycle_id, day, status, day_no, resting_user_id)
VALUES (@id::uuid, @group_id::uuid, @cycle_id::uuid, @day::date,
        @status::text, @day_no::int, @resting::uuid)
''';

  /// Every pair of the day, in one statement however many pairs.
  static const String pairsInsertSql = '''
INSERT INTO "group".group_duel_pairs
  (day_id, cycle_id, first_user_id, second_user_id, first_points,
   second_points, result)
SELECT @day_id::uuid, @cycle_id::uuid, p.first_user_id, p.second_user_id,
       p.first_points, p.second_points, p.result
FROM unnest(
  string_to_array(@first_ids::text, ',')::uuid[],
  string_to_array(@second_ids::text, ',')::uuid[],
  string_to_array(@first_points::text, ',')::int[],
  string_to_array(@second_points::text, ',')::int[],
  string_to_array(@results::text, ',')::text[]
) AS p(first_user_id, second_user_id, first_points, second_points, result)
''';

  /// The guards of 0245 a lost race or an out-of-order day runs into.
  static const Set<String> _notTheNextDay = <String>{
    'group_duel_days_group_day_uniq',
    'group_duel_days_cycle_no_uniq',
    'group_duel_days_in_order',
    'group_duel_days_in_sequence',
    'group_duel_days_cycle_full',
    'group_duel_days_current_cycle',
    'group_duel_cycles_group_no_uniq',
    'group_duel_cycles_group_start_uniq',
    'group_duel_cycles_in_order',
    'group_duel_cycles_after_last_day',
  };

  /// unique, foreign key, check (the triggers of 0245 raise this one) and
  /// exclusion violations.
  static const Set<String> _integrityCodes = <String>{
    '23505',
    '23503',
    '23514',
    '23P01',
  };

  /// The code of a day that is written already or is not the next one.
  static const String dayExistsCode = 'group_duel.day_exists';

  /// The code of any other refusal of the database.
  static const String writeRefusedCode = 'group_duel.write_refused';

  static const AppError _dayExists = AppError.invariant(
    dayExistsCode,
    'The day is already written or is not the next day of the group',
  );

  static const AppError _refused = AppError.invariant(
    writeRefusedCode,
    'The database refused to write the group duel day',
  );

  static const AppError _corrupt = AppError.invariant(
    'group_duel.row_corrupt',
    'A stored group duel state row could not be read',
  );

  static final RegExp _dateShape = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  @override
  Future<Result<GroupDuelState>> stateOf(GroupId groupId) async {
    final cycleResult = await _connection.query(
      stateSql,
      parameters: {'group_id': groupId.value},
    );
    if (cycleResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(cycleResult.error);
    }
    final cycleRows = (cycleResult as Ok<List<Map<String, dynamic>>>).value;
    if (cycleRows.isEmpty) {
      return const Result.ok(GroupDuelState());
    }
    if (cycleRows.length != 1) {
      return const Result.err(_corrupt);
    }
    final row = cycleRows[0];
    final id = GroupDuelCycleId.tryParse(row['id']?.toString());
    final cycleNo = _int(row['cycle_no']);
    final startsOn = _date(row['starts_on']);
    final settledDays = _int(row['settled_days']);
    final lastDay = _date(row['last_day']);
    if (id is Err<GroupDuelCycleId> ||
        cycleNo == null ||
        cycleNo < 1 ||
        startsOn == null ||
        settledDays == null ||
        settledDays < 0 ||
        lastDay == null) {
      return const Result.err(_corrupt);
    }
    final cycleId = (id as Ok<GroupDuelCycleId>).value;

    final rosterResult = await _connection.query(
      rosterSql,
      parameters: {'cycle_id': cycleId.value},
    );
    if (rosterResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(rosterResult.error);
    }
    final roster = <UserId>[];
    for (final memberRow
        in (rosterResult as Ok<List<Map<String, dynamic>>>).value) {
      final member = UserId.tryParse(memberRow['user_id']?.toString());
      if (member is Err<UserId>) {
        return const Result.err(_corrupt);
      }
      roster.add((member as Ok<UserId>).value);
    }
    if (roster.isEmpty) {
      return const Result.err(_corrupt);
    }
    return Result.ok(
      GroupDuelState(
        cycle: GroupDuelCycleState(
          id: cycleId,
          cycleNo: cycleNo,
          startsOn: startsOn,
          roster: List<UserId>.unmodifiable(roster),
          settledDays: settledDays,
        ),
        lastDay: lastDay,
      ),
    );
  }

  @override
  Future<Result<void>> writeDay(GroupDuelDayWrite write) async {
    final result = await _connection.runInTransaction<void>((tx) async {
      final locked = await tx.query(
        lockSql,
        parameters: {'group_id': write.groupId.value},
      );
      if (locked is Err<List<Map<String, dynamic>>>) {
        return Result.err(locked.error);
      }
      if ((locked as Ok<List<Map<String, dynamic>>>).value.isEmpty) {
        return const Result.err(_refused);
      }
      AppError? error;
      final newCycle = write.newCycle;
      if (newCycle != null) {
        error = await _run(tx, cycleInsertSql, {
          'id': newCycle.id.value,
          'group_id': write.groupId.value,
          'cycle_no': newCycle.cycleNo,
          'starts_on': _dayString(newCycle.startsOn),
        });
        error ??= await _run(tx, membersInsertSql, {
          'cycle_id': newCycle.id.value,
          'user_ids': newCycle.roster.map((u) => u.value).join(','),
        });
      }
      error ??= await _run(tx, dayInsertSql, {
        'id': write.dayId.value,
        'group_id': write.groupId.value,
        'cycle_id': write.cycleId.value,
        'day': _dayString(write.day),
        'status': write.status.wireValue,
        'day_no': write.dayNo,
        'resting': write.resting?.value,
      });
      if (write.pairs.isNotEmpty) {
        error ??= await _run(tx, pairsInsertSql, {
          'day_id': write.dayId.value,
          'cycle_id': write.cycleId.value,
          'first_ids': write.pairs.map((p) => p.first.value).join(','),
          'second_ids': write.pairs.map((p) => p.second.value).join(','),
          'first_points': write.pairs.map((p) => p.firstPoints).join(','),
          'second_points': write.pairs.map((p) => p.secondPoints).join(','),
          'results': write.pairs.map((p) => _resultWire(p.result)).join(','),
        });
      }
      return error == null ? const Result.ok(null) : Result.err(error);
    });
    return switch (result) {
      Ok<void>() => const Result.ok(null),
      Err<void>(:final error) => Result.err(_typed(error)),
    };
  }

  /// What the database's refusal [code] (a SQLSTATE) of [constraint] means:
  /// the day is not the next one, or a refusal of any other guard of 0245.
  /// Null for anything that is not an integrity violation (an outage stays
  /// transient). Public because a real `ServerException` cannot be built in a
  /// test.
  static AppError? refusalOf({String? code, String? constraint}) {
    if (code == null || !_integrityCodes.contains(code)) {
      return null;
    }
    if (constraint != null && _notTheNextDay.contains(constraint)) {
      return _dayExists;
    }
    return _refused;
  }

  static AppError _typed(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return refusalOf(code: cause.code, constraint: cause.constraintName) ??
        error;
  }

  /// Runs one write; its error, or null when it went through.
  static Future<AppError?> _run(
    DbExecutor tx,
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final result = await tx.query(sql, parameters: parameters);
    return result is Err<List<Map<String, dynamic>>> ? result.error : null;
  }

  static String _resultWire(GroupDuelResult result) => switch (result) {
    GroupDuelResult.firstWins => 'first_wins',
    GroupDuelResult.secondWins => 'second_wins',
    GroupDuelResult.draw => 'draw',
  };

  /// The Riyadh day as the database stores it: a `YYYY-MM-DD` date.
  static String _dayString(DateTime day) {
    final utc = day.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${utc.year.toString().padLeft(4, '0')}-'
        '${two(utc.month)}-${two(utc.day)}';
  }

  /// A `YYYY-MM-DD` date as the UTC midnight carrying that day.
  static DateTime? _date(Object? raw) {
    final match = _dateShape.firstMatch(raw?.toString() ?? '');
    if (match == null) {
      return null;
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final date = DateTime.utc(year, month, day);
    if (date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  static int? _int(Object? raw) => int.tryParse(raw?.toString() ?? '');
}
