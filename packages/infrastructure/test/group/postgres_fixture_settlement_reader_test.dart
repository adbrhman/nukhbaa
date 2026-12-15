import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/group/postgres_fixture_settlement_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08d1
typedef _Rows = List<Map<String, dynamic>>;

FixtureRef _fixture(int i) =>
    FixtureRef('f0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

Map<String, dynamic> _row(int fixture, {required bool settled}) => {
  'fixture_id': _fixture(fixture).value,
  'settled': settled,
};

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._response);

  final Result<_Rows> _response;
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

Future<Result<Set<FixtureRef>>> _settled(
  _FakeConnection db,
  List<FixtureRef> fixtures,
  List<UserId> players,
) => PostgresFixtureSettlementReader(
  db,
).settledAmong(fixtures: fixtures, players: players);

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  test('answers the fixtures the database calls settled', () async {
    final db = _FakeConnection(
      Result.ok([
        _row(1, settled: true),
        _row(2, settled: false),
        _row(3, settled: true),
      ]),
    );

    final result = await _settled(
      db,
      [_fixture(1), _fixture(2), _fixture(3)],
      [_user(1)],
    );

    expect((result as Ok<Set<FixtureRef>>).value, {_fixture(1), _fixture(3)});
  });

  test('none settled is an empty set, not an error', () async {
    final db = _FakeConnection(
      Result.ok([_row(1, settled: false), _row(2, settled: false)]),
    );

    final result = await _settled(db, [_fixture(1), _fixture(2)], [_user(1)]);

    expect((result as Ok<Set<FixtureRef>>).value, isEmpty);
  });

  test('no fixture asks nothing', () async {
    final db = _FakeConnection(const Result.ok(<Map<String, dynamic>>[]));

    final result = await _settled(db, const [], [_user(1)]);

    expect((result as Ok<Set<FixtureRef>>).value, isEmpty);
    expect(db.parameters, isEmpty);
  });

  test('asks for each fixture and each player once', () async {
    final db = _FakeConnection(Result.ok([_row(1, settled: true)]));

    await _settled(
      db,
      [_fixture(1), _fixture(1)],
      [_user(1), _user(2), _user(1)],
    );

    expect(db.parameters.single['fixture_ids'], [_fixture(1).value]);
    expect(db.parameters.single['user_ids'], [_user(1).value, _user(2).value]);
  });

  test(
    'no player still asks: a fixture nobody predicted can be settled',
    () async {
      final db = _FakeConnection(Result.ok([_row(1, settled: true)]));

      final result = await _settled(db, [_fixture(1)], const []);

      expect((result as Ok<Set<FixtureRef>>).value, {_fixture(1)});
      expect(db.parameters.single['user_ids'], isEmpty);
    },
  );

  test('gives back the id as the caller spelled it', () async {
    final asked = FixtureRef(_fixture(1).value.toUpperCase());
    final db = _FakeConnection(Result.ok([_row(1, settled: true)]));

    final result = await _settled(db, [asked], [_user(1)]);

    expect((result as Ok<Set<FixtureRef>>).value, {asked});
    expect(db.parameters.single['fixture_ids'], [_fixture(1).value]);
  });

  test('a row for a fixture that was not asked is reported', () async {
    final db = _FakeConnection(Result.ok([_row(9, settled: true)]));

    expect(
      _code(await _settled(db, [_fixture(1)], [_user(1)])),
      'group_duel.row_corrupt',
    );
  });

  test('a row of the wrong shape is reported', () async {
    final db = _FakeConnection(
      Result.ok([
        {'fixture_id': _fixture(1).value, 'settled': 't'},
      ]),
    );

    expect(
      _code(await _settled(db, [_fixture(1)], [_user(1)])),
      'group_duel.row_corrupt',
    );
  });

  test('a database failure reaches the caller as it is', () async {
    final db = _FakeConnection(
      const Result.err(AppError.transient('db.query_failed', 'down')),
    );

    final result = await _settled(db, [_fixture(1)], [_user(1)]);

    expect((result as Err<Set<FixtureRef>>).error.kind, ErrorKind.transient);
    expect(_code(result), 'db.query_failed');
  });
}
