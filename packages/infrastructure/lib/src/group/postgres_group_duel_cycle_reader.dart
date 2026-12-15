import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

// NKsqd08d2b
/// Postgres adapter for [GroupDuelCycleReader] (sqd08d2b; tables
/// `group.group_duel_cycles`, `group_duel_members`, `group_duel_days` and
/// `group_duel_pairs`, migration 0245; docs/handoff/two-leg-duels-plan.md,
/// section 6b).
///
/// Three statements answer a cycle, however many duels it holds: the cycle
/// row with the number of its settled days, then its frozen roster, then every
/// duel of its settled days. The points and results are the stored ones, never
/// worked out again, so the standings built from them can never disagree with
/// the days the store wrote. When the cycle does not exist only the first
/// statement runs.
///
/// A cycle that is not written is `Ok(null)`: the group has played none, the
/// number is beyond the newest, it does not play duels, or it does not exist
/// -- which of these it is is the use-case's business, not the reader's.
///
/// Never throws; binds every value through a `@named` parameter. Reads only.
final class PostgresGroupDuelCycleReader implements GroupDuelCycleReader {
  /// Creates the reader over [_connection].
  const PostgresGroupDuelCycleReader(this._connection);

  final PostgresConnection _connection;

  /// The cycle asked for, or the newest of the group when no number is given.
  static const String cycleSql = '''
SELECT
  c.id::text AS id,
  c.group_id::text AS group_id,
  c.cycle_no::text AS cycle_no,
  c.starts_on::text AS starts_on,
  (
    SELECT count(*)
    FROM "group".group_duel_days d
    WHERE d.cycle_id = c.id AND d.status = 'settled'
  )::text AS settled_days
FROM "group".group_duel_cycles c
WHERE c.group_id = @group_id::uuid
  AND (@cycle_no::int IS NULL OR c.cycle_no = @cycle_no::int)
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

  /// Every duel of the settled days of the cycle, in the order they were
  /// played.
  static const String meetingsSql = '''
SELECT
  p.first_user_id::text AS first_user_id,
  p.second_user_id::text AS second_user_id,
  p.first_points::text AS first_points,
  p.second_points::text AS second_points,
  p.result
FROM "group".group_duel_pairs p
JOIN "group".group_duel_days d ON d.id = p.day_id
WHERE p.cycle_id = @cycle_id::uuid
ORDER BY d.day_no, p.first_user_id
''';

  static const AppError _corrupt = AppError.invariant(
    'group_duel.row_corrupt',
    'A stored group duel cycle row could not be read',
  );

  static final RegExp _dateShape = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  @override
  Future<Result<GroupDuelCycleRead?>> cycleOf({
    required GroupId groupId,
    int? cycleNo,
  }) async {
    final cycleResult = await _connection.query(
      cycleSql,
      parameters: {'group_id': groupId.value, 'cycle_no': cycleNo},
    );
    if (cycleResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(cycleResult.error);
    }
    final cycleRows = (cycleResult as Ok<List<Map<String, dynamic>>>).value;
    if (cycleRows.isEmpty) {
      return const Result.ok(null);
    }
    if (cycleRows.length != 1) {
      return const Result.err(_corrupt);
    }
    final row = cycleRows[0];
    if (row['group_id']?.toString() != groupId.value) {
      return const Result.err(_corrupt);
    }
    final cycleId = row['id']?.toString();
    final number = _int(row['cycle_no']);
    final settledDays = _int(row['settled_days']);
    final startsOn = _date(row['starts_on']);
    if (cycleId == null ||
        number == null ||
        number < 1 ||
        settledDays == null ||
        settledDays < 0 ||
        startsOn == null) {
      return const Result.err(_corrupt);
    }

    final rosterResult = await _connection.query(
      rosterSql,
      parameters: {'cycle_id': cycleId},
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

    final meetingsResult = await _connection.query(
      meetingsSql,
      parameters: {'cycle_id': cycleId},
    );
    if (meetingsResult is Err<List<Map<String, dynamic>>>) {
      return Result.err(meetingsResult.error);
    }
    final meetings = <GroupDuelMeeting>[];
    for (final meetingRow
        in (meetingsResult as Ok<List<Map<String, dynamic>>>).value) {
      final meeting = _meeting(meetingRow);
      if (meeting is Err<GroupDuelMeeting>) {
        return const Result.err(_corrupt);
      }
      meetings.add((meeting as Ok<GroupDuelMeeting>).value);
    }

    return Result.ok(
      GroupDuelCycleRead(
        groupId: groupId,
        cycleNo: number,
        startsOn: startsOn,
        roster: List<UserId>.unmodifiable(roster),
        settledDays: settledDays,
        meetings: List<GroupDuelMeeting>.unmodifiable(meetings),
      ),
    );
  }

  /// One duel read back, or corrupt when its shape or ids do not parse.
  static Result<GroupDuelMeeting> _meeting(Map<String, dynamic> row) {
    final first = UserId.tryParse(row['first_user_id']?.toString());
    final second = UserId.tryParse(row['second_user_id']?.toString());
    final firstPoints = _int(row['first_points']);
    final secondPoints = _int(row['second_points']);
    final result = _result(row['result']);
    if (first is Err<UserId> ||
        second is Err<UserId> ||
        firstPoints == null ||
        secondPoints == null ||
        result == null) {
      return const Result.err(_corrupt);
    }
    return Result.ok(
      GroupDuelMeeting(
        first: (first as Ok<UserId>).value,
        second: (second as Ok<UserId>).value,
        firstPoints: firstPoints,
        secondPoints: secondPoints,
        result: result,
      ),
    );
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
