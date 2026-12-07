import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/platform/postgres_play_update_policy_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._response);

  final Result<List<Map<String, dynamic>>> _response;

  final List<String> sqls = [];
  final List<Map<String, Object?>> params = [];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    params.add(parameters);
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

/// Answers each query with the next scripted result (asking for one more than
/// was scripted fails the test) and says whether the transaction would have
/// committed: its action returned [Ok].
final class _Script implements PostgresConnection {
  _Script(this._responses);

  final List<Result<List<Map<String, dynamic>>>> _responses;

  final List<String> sqls = [];
  final List<Map<String, Object?>> params = [];
  bool? committed;

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    params.add(parameters);
    return _responses[sqls.length - 1];
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) async {
    final Result<T> result = await action(this);
    committed = result is Ok<T>;
    return result;
  }

  @override
  Future<void> close() async {}
}

/// The row mapping of the Play update-policy adapter (script 253). The SQL
/// is checked against the schema by `0206_play_min_build_test.sql`.
void main() {
  test('reads the Play column only, and none as null', () async {
    final _FakeConnection connection = _FakeConnection(
      const Result.ok([
        {'min_build_number': 845},
      ]),
    );
    final AppUpdatePolicyStore unset = PostgresPlayUpdatePolicyStore(
      _FakeConnection(
        const Result.ok([
          {'min_build_number': null},
        ]),
      ),
    );

    expect(
      (await PostgresPlayUpdatePolicyStore(connection).minSupportedBuild()
              as Ok<int?>)
          .value,
      845,
    );
    expect(connection.sqls.single, PostgresPlayUpdatePolicyStore.readSql);
    expect(connection.sqls.single, contains('min_play_build_number'));
    expect((await unset.minSupportedBuild() as Ok<int?>).value, isNull);
  });

  test('writes the Play number and who set it, never the APK one', () async {
    final _FakeConnection connection = _FakeConnection(
      const Result.ok([
        {'min_build_number': 845},
      ]),
    );

    final Result<int?> stored = await PostgresPlayUpdatePolicyStore(
      connection,
    ).setMinSupportedBuild(buildNumber: 845, by: const UserId('u-1'));

    expect((stored as Ok<int?>).value, 845);
    expect(connection.sqls.single, PostgresPlayUpdatePolicyStore.writeSql);
    expect(connection.sqls.single, isNot(contains('SET min_build_number')));
    expect(connection.params.single, {
      'min_build_number': 845,
      'updated_by': 'u-1',
    });
  });

  test('a database failure is an error, not a minimum', () async {
    final AppUpdatePolicyStore store = PostgresPlayUpdatePolicyStore(
      _FakeConnection(const Result.err(AppError.transient('db.down', 'down'))),
    );

    expect(await store.minSupportedBuild(), isA<Err<int?>>());
  });

  group('change (migration 0234, sec02c)', () {
    const UserId owner = UserId('u-1');

    test('reads the figure it replaces, writes, then records, in one '
        'transaction', () async {
      final _Script connection = _Script([
        const Result.ok([
          {'previous_build': 845},
        ]),
        const Result.ok([
          {'min_build_number': 900},
        ]),
        const Result.ok([]),
      ]);

      final Result<int?> stored =
          await PostgresPlayUpdatePolicyStore(connection).change(
            buildNumber: 900,
            by: owner,
            reason: '  raised after the fix shipped in 900  ',
          );

      expect((stored as Ok<int?>).value, 900);
      expect(connection.sqls, [
        PostgresPlayUpdatePolicyStore.previousForUpdateSql,
        PostgresPlayUpdatePolicyStore.writeSql,
        PostgresPlayUpdatePolicyStore.recordChangeSql,
      ]);
      expect(
        PostgresPlayUpdatePolicyStore.previousForUpdateSql,
        contains('FOR UPDATE'),
      );
      expect(connection.params[1], {
        'min_build_number': 900,
        'updated_by': 'u-1',
      });
      expect(connection.params[2], {
        'previous_build': 845,
        'new_build': 900,
        'changed_by': 'u-1',
        'reason': 'raised after the fix shipped in 900',
      });
      expect(connection.committed, isTrue);
      for (final String sql in connection.sqls) {
        expect(sql, isNot(contains('SET min_build_number')));
      }
    });

    test('the first change has no previous figure', () async {
      for (final Result<List<Map<String, dynamic>>> read in [
        const Result.ok([
          {'previous_build': null},
        ]),
        const Result.ok([]),
      ]) {
        final _Script connection = _Script([
          read,
          const Result.ok([
            {'min_build_number': 845},
          ]),
          const Result.ok([]),
        ]);

        await PostgresPlayUpdatePolicyStore(
          connection,
        ).change(buildNumber: 845, by: owner, reason: 'first version live');

        expect(connection.params[2]['previous_build'], isNull);
        expect(connection.params[2]['new_build'], 845);
        expect(connection.committed, isTrue);
      }
    });

    test('a clear is recorded with a null new figure', () async {
      final _Script connection = _Script([
        const Result.ok([
          {'previous_build': 900},
        ]),
        const Result.ok([
          {'min_build_number': null},
        ]),
        const Result.ok([]),
      ]);

      final Result<int?> stored =
          await PostgresPlayUpdatePolicyStore(connection).change(
            buildNumber: null,
            by: owner,
            reason: 'taken back: 900 is not live yet',
          );

      expect((stored as Ok<int?>).value, isNull);
      expect(connection.params[2]['previous_build'], 900);
      expect(connection.params[2]['new_build'], isNull);
      expect(connection.committed, isTrue);
    });

    test('a record that cannot be written undoes the change', () async {
      final _Script connection = _Script([
        const Result.ok([
          {'previous_build': 845},
        ]),
        const Result.ok([
          {'min_build_number': 900},
        ]),
        const Result.err(AppError.transient('db.down', 'down')),
      ]);

      final Result<int?> result = await PostgresPlayUpdatePolicyStore(
        connection,
      ).change(buildNumber: 900, by: owner, reason: 'raised');

      expect(result, isA<Err<int?>>());
      expect(connection.committed, isFalse);
    });

    test('a failed write records nothing', () async {
      final _Script connection = _Script([
        const Result.ok([
          {'previous_build': 845},
        ]),
        const Result.err(AppError.transient('db.down', 'down')),
      ]);

      final Result<int?> result = await PostgresPlayUpdatePolicyStore(
        connection,
      ).change(buildNumber: 900, by: owner, reason: 'raised');

      expect(result, isA<Err<int?>>());
      expect(connection.sqls, hasLength(2));
      expect(connection.committed, isFalse);
    });

    test('a failed read of the previous figure writes nothing', () async {
      final _Script connection = _Script([
        const Result.err(AppError.transient('db.down', 'down')),
      ]);

      final Result<int?> result = await PostgresPlayUpdatePolicyStore(
        connection,
      ).change(buildNumber: 900, by: owner, reason: 'raised');

      expect(result, isA<Err<int?>>());
      expect(connection.sqls, hasLength(1));
      expect(connection.committed, isFalse);
    });
  });
}
