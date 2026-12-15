import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/group/postgres_group_duel_directory.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08d1
typedef _Rows = List<Map<String, dynamic>>;

GroupId _group(int i) =>
    GroupId('90000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

Map<String, dynamic> _row(int group) => {'id': _group(group).value};

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._response);

  final Result<_Rows> _response;
  final List<String> statements = [];
  final List<Map<String, Object?>> parameters = [];

  @override
  Future<Result<_Rows>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    final named = {
      for (final m in RegExp(r'(?<!@)@([a-z_]+)').allMatches(sql)) m.group(1)!,
    };
    expect(parameters.keys.toSet(), named, reason: sql);
    statements.add(sql);
    this.parameters.add(parameters);
    return _response;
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

Future<Result<List<GroupId>>> _list(_FakeConnection db) =>
    PostgresGroupDuelDirectory(db).duelsGroups();

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  test('lists the groups in the order the database gives', () async {
    final db = _FakeConnection(Result.ok([_row(3), _row(1), _row(2)]));

    final result = await _list(db);

    expect((result as Ok<List<GroupId>>).value, [
      _group(3),
      _group(1),
      _group(2),
    ]);
  });

  test('no group plays duels yet: an empty list, not an error', () async {
    final db = _FakeConnection(const Result.ok(<Map<String, dynamic>>[]));

    final result = await _list(db);

    expect((result as Ok<List<GroupId>>).value, isEmpty);
  });

  test('asks only for duels groups, oldest first, with no parameter', () async {
    final db = _FakeConnection(Result.ok([_row(1)]));

    await _list(db);

    final sql = db.statements.single;
    expect(sql, contains("g.system = 'duels'"));
    expect(sql, contains('ORDER BY g.created_at, g.id'));
    expect(db.parameters.single, isEmpty);
  });

  test('the answer cannot be changed by the caller', () async {
    final db = _FakeConnection(Result.ok([_row(1)]));

    final result = await _list(db);

    expect(
      () => (result as Ok<List<GroupId>>).value.add(_group(2)),
      throwsUnsupportedError,
    );
  });

  test('a malformed id is reported', () async {
    final db = _FakeConnection(
      const Result.ok([
        {'id': 'not-a-uuid'},
      ]),
    );

    expect(_code(await _list(db)), 'group_duel.row_corrupt');
  });

  test('a row without an id is reported', () async {
    final db = _FakeConnection(
      const Result.ok([
        {'id': null},
      ]),
    );

    expect(_code(await _list(db)), 'group_duel.row_corrupt');
  });

  test('a database failure reaches the caller as it is', () async {
    final db = _FakeConnection(
      const Result.err(AppError.transient('db.query_failed', 'down')),
    );

    final result = await _list(db);

    expect((result as Err<List<GroupId>>).error.kind, ErrorKind.transient);
    expect(_code(result), 'db.query_failed');
  });
}
