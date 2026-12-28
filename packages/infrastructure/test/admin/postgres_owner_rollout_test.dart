import 'package:application/application.dart';
import 'package:infrastructure/src/admin/postgres_owner_switches.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// Answers every query with [_answer].
final class _Connection implements PostgresConnection {
  _Connection(this._answer);

  final Result<List<Map<String, dynamic>>> _answer;
  final List<String> sql = <String>[];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    this.sql.add(sql);
    return _answer;
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) => action(this);

  @override
  Future<void> close() async {}
}

Future<Result<int>> _read(List<Map<String, dynamic>> rows) =>
    PostgresOwnerSwitches(
      _Connection(Result.ok(rows)),
    ).rolloutPercent(OwnerSwitch.friendDuels);

/// Its column is checked by
/// `supabase/tests/0255_owner_switch_rollout_test.sql`.
void main() {
  test('reads the share of the switch', () async {
    final result = await _read([
      {'rollout_percent': 25},
    ]);

    expect((result as Ok<int>).value, 25);
  });

  test('a switch without its row is not narrowed', () async {
    final result = await _read([]);

    expect((result as Ok<int>).value, 100);
  });

  test('a share that is not 0..100 is a corrupt row', () async {
    for (final Object? bad in <Object?>[null, '25', -1, 101]) {
      final result = await _read([
        {'rollout_percent': bad},
      ]);

      expect((result as Err<int>).error.code, 'ops.row_corrupt');
    }
  });
}
