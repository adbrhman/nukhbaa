import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

// NKsqd08d2a
/// Postgres adapter for [GroupDuelDayReader] (sqd08d2a; tables
/// `group.group_duel_days`, `group_duel_cycles`, `group_duel_members` and
/// `group_duel_pairs`, migration 0245; docs/handoff/two-leg-duels-plan.md,
/// section 6b).
///
/// Two statements answer a day, however many pairs it has: the day row with
/// the number of its cycle and the size of its frozen roster, then the pairs
/// of a settled day (a cancelled day has no pairs, so none is asked for). The
/// points and results are the stored ones, never worked out again, so a day
/// read back can never disagree with what the store wrote.
///
/// A day that is not written is `Ok(null)`: the day is not over yet, was
/// never decided, or the group does not exist -- which of these it is is the
/// use-case's business, not the reader's.
///
/// Never throws; binds every value through a `@named` parameter. Reads only.
final class PostgresGroupDuelDayReader implements GroupDuelDayReader {
  /// Creates the reader over [_connection].
  const PostgresGroupDuelDayReader(this._connection);

  final PostgresConnection _connection;

  /// The written day with its cycle's number and frozen-roster size.
  static const String daySql = '''
SELECT
  d.id::text AS id,
  d.group_id::text AS group_id,
  d.status,
  d.day_no::text AS day_no,
  d.resting_user_id::text AS resting_user_id,
  c.cycle_no::text AS cycle_no,
  roster.cnt::text AS roster_size
FROM "group".group_duel_days d
JOIN "group".group_duel_cycles c ON c.id = d.cycle_id
JOIN LATERAL (
  SELECT count(*) AS cnt
  FROM "group".group_duel_members m
  WHERE m.cycle_id = d.cycle_id
) roster ON true
WHERE d.group_id = @group_id::uuid AND d.day = @day::date
''';

  /// The pairs of a settled day, in a stable order.
  static const String pairsSql = '''
SELECT
  p.first_user_id::text AS first_user_id,
  p.second_user_id::text AS second_user_id,
  p.first_points::text AS first_points,
  p.second_points::text AS second_points,
  p.result
FROM "group".group_duel_pairs p
WHERE p.day_id = @day_id::uuid
ORDER BY p.first_user_id
''';

  static const AppError _corrupt = AppError.invariant(
    'group_duel.row_corrupt',
    'A stored group duel day row could not be read',
  );

  @override
  Future<Result<GroupDuelDayRead?>> dayOf({
    required GroupId groupId,
    required DateTime day,
  }) async {
    final dayResult = await _connection.query(
      daySql,
      parameters: {'group_id': groupId.value, 'day': _dayString(day)},
    );
    if (dayResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(dayResult.error);
    }
    final dayRows = (dayResult as Ok<List<Map<String, dynamic>>>).value;
    if (dayRows.isEmpty) {
      return const Result.ok(null);
    }
    if (dayRows.length != 1) {
      return const Result.err(_corrupt);
    }
    final row = dayRows[0];
    if (row['group_id']?.toString() != groupId.value) {
      return const Result.err(_corrupt);
    }
    final cycleNo = _int(row['cycle_no']);
    final rosterSize = _int(row['roster_size']);
    final status = _status(row['status']);
    if (cycleNo == null || rosterSize == null || status == null) {
      return const Result.err(_corrupt);
    }
    int? dayNo;
    UserId? resting;
    List<Map<String, dynamic>> pairRows = const <Map<String, dynamic>>[];
    if (status == GroupDuelDayStatus.settled) {
      final dayId = row['id']?.toString();
      dayNo = _int(row['day_no']);
      if (dayId == null || dayNo == null) {
        return const Result.err(_corrupt);
      }
      final restingId = row['resting_user_id']?.toString();
      if (restingId != null) {
        final parsed = UserId.tryParse(restingId);
        if (parsed is Err<UserId>) {
          return const Result.err(_corrupt);
        }
        resting = (parsed as Ok<UserId>).value;
      }
      final pairsResult = await _connection.query(
        pairsSql,
        parameters: {'day_id': dayId},
      );
      if (pairsResult is Err<List<Map<String, dynamic>>>) {
        return Result.err(pairsResult.error);
      }
      pairRows = (pairsResult as Ok<List<Map<String, dynamic>>>).value;
    }
    final pairs = <GroupDuelDayPair>[];
    for (final pairRow in pairRows) {
      final pair = _pair(pairRow);
      if (pair is Err<GroupDuelDayPair>) {
        return const Result.err(_corrupt);
      }
      pairs.add((pair as Ok<GroupDuelDayPair>).value);
    }
    return Result.ok(
      GroupDuelDayRead(
        groupId: groupId,
        cycleNo: cycleNo,
        rosterSize: rosterSize,
        day: day.toUtc(),
        status: status,
        dayNo: dayNo,
        resting: resting,
        pairs: List<GroupDuelDayPair>.unmodifiable(pairs),
      ),
    );
  }

  /// One pair read back, or corrupt when its shape or ids do not parse.
  static Result<GroupDuelDayPair> _pair(Map<String, dynamic> row) {
    final firstId = row['first_user_id']?.toString();
    final secondId = row['second_user_id']?.toString();
    final firstPoints = _int(row['first_points']);
    final secondPoints = _int(row['second_points']);
    final result = _result(row['result']);
    if (firstId == null || secondId == null) {
      return const Result.err(_corrupt);
    }
    final first = UserId.tryParse(firstId);
    final second = UserId.tryParse(secondId);
    if (first is Err<UserId> ||
        second is Err<UserId> ||
        firstPoints == null ||
        secondPoints == null ||
        result == null) {
      return const Result.err(_corrupt);
    }
    return Result.ok(
      GroupDuelDayPair(
        first: (first as Ok<UserId>).value,
        second: (second as Ok<UserId>).value,
        firstPoints: firstPoints,
        secondPoints: secondPoints,
        result: result,
      ),
    );
  }

  /// The Riyadh day as the database stores it: a `YYYY-MM-DD` date.
  static String _dayString(DateTime day) {
    final utc = day.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${utc.year.toString().padLeft(4, '0')}-'
        '${two(utc.month)}-${two(utc.day)}';
  }

  static int? _int(Object? raw) => int.tryParse(raw?.toString() ?? '');

  static GroupDuelDayStatus? _status(Object? raw) {
    switch (raw?.toString()) {
      case 'settled':
        return GroupDuelDayStatus.settled;
      case 'cancelled':
        return GroupDuelDayStatus.cancelled;
      default:
        return null;
    }
  }

  static GroupDuelResult? _result(Object? raw) {
    switch (raw?.toString()) {
      case 'first_wins':
        return GroupDuelResult.firstWins;
      case 'second_wins':
        return GroupDuelResult.secondWins;
      case 'draw':
        return GroupDuelResult.draw;
      default:
        return null;
    }
  }
}
