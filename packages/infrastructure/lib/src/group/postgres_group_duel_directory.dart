import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

// NKsqd08d1
/// Postgres adapter for [GroupDuelDirectory] (sqd08d1; migration 0243 added
/// the column, docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// Lists the groups whose `system` is `duels`. The order is stable while no
/// group is made or deleted (the port's contract): the time the group was
/// created, then its id, so a run that stops part-way meets the same groups
/// in the same order on the next one. A group's system is chosen when it is
/// made, so no group enters or leaves the list by itself.
///
/// The adapter decides nothing about a group's roster, days or cycles.
///
/// Never throws; the statement holds no parameter. Reads only.
final class PostgresGroupDuelDirectory implements GroupDuelDirectory {
  /// Creates the directory over [_connection].
  const PostgresGroupDuelDirectory(this._connection);

  final PostgresConnection _connection;

  /// The id of every group that plays the daily duels.
  static const String groupsSql = '''
SELECT g.id::text AS id
FROM "group".groups g
WHERE g.system = 'duels'
ORDER BY g.created_at, g.id
''';

  static const AppError _corrupt = AppError.transient(
    'group_duel.row_corrupt',
    'A stored group duel row could not be read',
  );

  @override
  Future<Result<List<GroupId>>> duelsGroups() async {
    final result = await _connection.query(groupsSql);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final groups = <GroupId>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final group = GroupId.tryParse(row['id']?.toString());
      if (group is Err<GroupId>) {
        return const Result.err(_corrupt);
      }
      groups.add((group as Ok<GroupId>).value);
    }
    return Result.ok(List<GroupId>.unmodifiable(groups));
  }
}
