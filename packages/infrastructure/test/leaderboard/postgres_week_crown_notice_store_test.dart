import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/leaderboard/postgres_week_crown_notice_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// Answers each statement by the first [answers] key its SQL contains.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this.answers);

  final Map<String, Result<List<Map<String, dynamic>>>> answers;
  final List<String> sqls = [];
  final List<Map<String, Object?>> params = [];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    params.add(parameters);
    for (final entry in answers.entries) {
      if (sql.contains(entry.key)) {
        return entry.value;
      }
    }
    return const Result.ok([]);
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

WeekWindow _week() =>
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

/// Hermetic tests of the answer mapping and the statement's shape. The SQL
/// itself has not been run against Postgres: the migration (0231) is applied
/// by hand before the server is deployed.
void main() {
  test('the first time a notice is recorded it is new', () async {
    final connection = _FakeConnection({
      'INSERT INTO competition.week_crown_notices': const Result.ok([
        {'kind': 'crowned'},
      ]),
    });

    final result = await PostgresWeekCrownNoticeStore(connection).noteOnce(
      week: _week(),
      kind: 'crowned',
      signature: '00000000-0000-4000-8231-000000000001',
    );

    expect((result as Ok<bool>).value, isTrue);
    expect(connection.params.single, {
      'week_start': '2026-11-30',
      'kind': 'crowned',
      'signature': '00000000-0000-4000-8231-000000000001',
    });
    // Telling the same thing twice is a no-op, not an error.
    expect(connection.sqls.single, contains('ON CONFLICT DO NOTHING'));
    expect(connection.sqls.single, contains('RETURNING kind'));
  });

  test('a notice already told answers no row, so it is not new', () async {
    final result = await PostgresWeekCrownNoticeStore(
      _FakeConnection({}),
    ).noteOnce(week: _week(), kind: 'held', signature: 'held');

    expect((result as Ok<bool>).value, isFalse);
  });

  test('a refused notice is the query\'s own error', () async {
    const failure = AppError.transient('db.query_failed', 'down');

    final result = await PostgresWeekCrownNoticeStore(
      _FakeConnection({
        'INSERT INTO competition.week_crown_notices': const Result.err(failure),
      }),
    ).noteOnce(week: _week(), kind: 'unknown', signature: 'x');

    expect((result as Err<bool>).error, failure);
  });

  test('the kinds are the five the table accepts', () {
    expect(WeekCrownNoticeStore.kinds, [
      'crowned',
      'tie',
      'changed',
      'empty',
      'held',
    ]);
  });
}
