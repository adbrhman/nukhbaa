import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_strength_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKtlg10b2
typedef _Rows = List<Map<String, dynamic>>;

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

Map<String, dynamic> _row(int user, int points, {int months = 1}) => {
  'user_id': _user(user).value,
  'points': points,
  'months': months,
};

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._rows);

  final _Rows _rows;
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
    return Result.ok(_rows);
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

final _at = DateTime.utc(2026, 12, 14, 9);

Future<Result<Map<UserId, int>>> _read(
  _FakeConnection db,
  List<UserId> players,
) => PostgresFriendDuelStrengthReader(
  db,
).currentPointsOf(players: players, at: _at);

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  test('reads the monthly points of each player', () async {
    final db = _FakeConnection([_row(1, 9), _row(2, 0)]);

    final result = await _read(db, [_user(1), _user(2)]);

    expect((result as Ok<Map<UserId, int>>).value, {_user(1): 9, _user(2): 0});
  });

  test('asks for the instant in UTC and each player once', () async {
    final db = _FakeConnection([_row(1, 9)]);

    await _read(db, [_user(1), _user(1)]);

    expect(db.parameters.single['at'], '2026-12-14T09:00:00.000Z');
    expect(db.parameters.single['user_ids'], [_user(1).value]);
  });

  test('no month running is an error, not zeros', () async {
    final db = _FakeConnection([_row(1, 0, months: 0)]);

    expect(_code(await _read(db, [_user(1)])), 'friend_duel.month_missing');
  });

  test('a missing player row is reported', () async {
    final db = _FakeConnection([_row(1, 9)]);

    expect(
      _code(await _read(db, [_user(1), _user(2)])),
      'friend_duel.row_corrupt',
    );
  });

  test('a row of the wrong shape is reported', () async {
    final db = _FakeConnection([
      {'user_id': _user(1).value, 'points': '9', 'months': 1},
    ]);

    expect(_code(await _read(db, [_user(1)])), 'friend_duel.row_corrupt');
  });

  test('no player asks nothing', () async {
    final db = _FakeConnection(const []);

    final result = await _read(db, const []);

    expect((result as Ok<Map<UserId, int>>).value, isEmpty);
    expect(db.parameters, isEmpty);
  });
}
