import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_month_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKtlg05b
typedef _Rows = List<Map<String, dynamic>>;

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

FriendDuel _room() {
  final created = FriendDuel.create(
    id: const FriendDuelId('d0000000-0000-4000-8000-000000000001'),
    groupId: const GroupId('90000000-0000-4000-8000-000000000001'),
    creatorId: _user(1),
    name: 'Cup',
    size: 12,
    createdAt: DateTime.utc(2026, 12, 14),
    mode: FriendDuelMode.teams,
    teamSize: 6,
  );
  return (created as Ok<FriendDuel>).value;
}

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

Future<Result<Map<UserId, int>>> _read(
  _FakeConnection db,
  List<UserId> players,
) => PostgresFriendDuelMonthReader(
  db,
).monthlyPointsOf(duel: _room(), players: players, roundNo: 3);

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  test('reads the points of each player for the round', () async {
    final db = _FakeConnection([_row(1, 9), _row(2, 0)]);

    final result = await _read(db, [_user(1), _user(2)]);

    expect((result as Ok<Map<UserId, int>>).value, {_user(1): 9, _user(2): 0});
    expect(db.parameters.single['round_no'], 3);
  });

  test('a round with no month is an error, not zeros', () async {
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

  test('no player asks nothing', () async {
    final db = _FakeConnection(const []);

    final result = await _read(db, const []);

    expect((result as Ok<Map<UserId, int>>).value, isEmpty);
    expect(db.parameters, isEmpty);
  });
}
