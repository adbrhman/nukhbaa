import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/scoring/postgres_fixture_month_freeze.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _fixture = FixtureRef('c8000000-0000-4000-8000-0000000000f1');

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._response);

  final Result<List<Map<String, dynamic>>> _response;
  String? sql;
  Map<String, Object?>? parameters;

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    this.sql = sql;
    this.parameters = parameters;
    return _response;
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) async => action(this);

  @override
  Future<void> close() async {}
}

PostgresFixtureMonthFreeze _freeze(
  Result<List<Map<String, dynamic>>> response,
) => PostgresFixtureMonthFreeze(_FakeConnection(response));

void main() {
  group('PostgresFixtureMonthFreeze', () {
    test('a fixture of a crowned month is frozen', () async {
      final connection = _FakeConnection(
        const Result.ok(<Map<String, dynamic>>[
          {'frozen': true},
        ]),
      );

      final result = await PostgresFixtureMonthFreeze(
        connection,
      ).isFrozen(_fixture);

      expect((result as Ok<bool>).value, isTrue);
      expect(connection.sql, contains('competition.season_fixtures'));
      expect(connection.sql, contains('competition.month_champions'));
      expect(connection.parameters, <String, Object?>{
        'fixture_id': 'c8000000-0000-4000-8000-0000000000f1',
      });
    });

    test('a fixture of no crowned month is not frozen', () async {
      final result = await _freeze(
        const Result.ok(<Map<String, dynamic>>[
          {'frozen': false},
        ]),
      ).isFrozen(_fixture);

      expect((result as Ok<bool>).value, isFalse);
    });

    test('a failed query is returned as it came', () async {
      final result = await _freeze(
        const Result.err(
          AppError.transient('db.query_timeout', 'Database query timed out'),
        ),
      ).isFrozen(_fixture);

      expect((result as Err<bool>).error.code, 'db.query_timeout');
    });

    test('an answer that is not a boolean fails instead of passing', () async {
      for (final response in <Result<List<Map<String, dynamic>>>>[
        const Result.ok(<Map<String, dynamic>>[]),
        const Result.ok(<Map<String, dynamic>>[
          {'frozen': null},
        ]),
        const Result.ok(<Map<String, dynamic>>[
          {'frozen': 'true'},
        ]),
      ]) {
        final result = await _freeze(response).isFrozen(_fixture);

        expect((result as Err<bool>).error.code, 'fixture.freeze_unreadable');
      }
    });
  });
}
