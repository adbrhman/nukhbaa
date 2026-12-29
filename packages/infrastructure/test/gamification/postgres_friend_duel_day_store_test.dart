import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_day_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

typedef _Rows = List<Map<String, dynamic>>;

/// Answers every query with [answer]. The SQL itself needs a real database.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this.answer);

  final Result<_Rows> answer;

  @override
  Future<Result<_Rows>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async => answer;

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) => action(this);

  @override
  Future<void> close() async {}
}

void main() {
  test('lockDue returns the number of days it kept', () async {
    final db = _FakeConnection(
      const Result.ok([
        {'days': 2},
      ]),
    );

    final result = await PostgresFriendDuelDayStore(db).lockDue();

    expect((result as Ok<int>).value, 2);
  });

  test('a day needs six fixtures, begins after the release and is kept '
      'once', () {
    const sql = PostgresFriendDuelDayStore.lockDueSql;
    expect(sql, contains('HAVING count(*) >= 6'));
    expect(sql, contains('min(o.kickoff_at) > c.started_at'));
    expect(sql, contains('min(o.kickoff_at) <= now()'));
    expect(sql, contains('ON CONFLICT (day) DO NOTHING'));
  });

  test('a failed query is returned as it is', () async {
    const error = AppError.transient('db.down', 'Down');
    final db = _FakeConnection(const Result.err(error));

    final result = await PostgresFriendDuelDayStore(db).lockDue();

    expect((result as Err<int>).error, error);
  });

  test('a row that cannot be read is a transient error', () async {
    final db = _FakeConnection(const Result.ok([]));

    final result = await PostgresFriendDuelDayStore(db).lockDue();

    expect((result as Err<int>).error.code, 'friend_duel.row_corrupt');
  });
}
