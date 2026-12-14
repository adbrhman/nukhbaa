import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_roster_store.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_store.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_team_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKtlg10c3
typedef _Rows = List<Map<String, dynamic>>;

const _duelId = FriendDuelId('d0000000-0000-4000-8000-000000000001');
final _at = DateTime.utc(2026, 12, 14, 9);

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

FriendDuelTeamId _teamId(int i) =>
    FriendDuelTeamId('e0000000-0000-4000-8000-00000000000$i');

DateTime _joined(int i) => DateTime.utc(2026, 12, 1, 0, i);

/// A room of two teams of six, organized by user 1.
_Rows _room([String status = 'gathering']) => [
  {
    'id': _duelId.value,
    'group_id': '90000000-0000-4000-8000-000000000001',
    'creator_id': _user(1).value,
    'name': 'Cup',
    'size': 12,
    'mode': 'teams',
    'team_size': 6,
    'status': status,
    'approved_by': null,
    'approved_at': null,
    'suspended_at': null,
    'deleted_at': null,
    'created_at': _at,
  },
];

/// Users 1 and 7 lead teams 1 and 2.
final _Rows _teams = [
  {'id': _teamId(1).value, 'leader_id': _user(1).value},
  {'id': _teamId(2).value, 'leader_id': _user(7).value},
];

/// Users 1 to 6 in team 1, and [second] players from user 7 in team 2.
_Rows _members([int second = 6]) => [
  for (var i = 1; i <= 6 + second; i++)
    {
      'team_id': _teamId(i <= 6 ? 1 : 2).value,
      'user_id': _user(i).value,
      'joined_at': _joined(i),
    },
];

/// Answers each query with the next scripted rows (none once they run out),
/// recording what was asked. The SQL itself needs a real database.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection([this._responses = const []]);

  final List<_Rows> _responses;
  int transactions = 0;
  final List<String> sqls = [];
  final List<Map<String, Object?>> parameters = [];

  @override
  Future<Result<_Rows>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    // The driver refuses a missing and a superfluous parameter alike.
    final named = {
      for (final m in RegExp(r'(?<!@)@([a-z_]+)').allMatches(sql)) m.group(1)!,
    };
    expect(parameters.keys.toSet(), named, reason: sql);
    final index = sqls.length;
    sqls.add(sql);
    this.parameters.add(parameters);
    return Result.ok(index < _responses.length ? _responses[index] : []);
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) async {
    transactions++;
    return action(this);
  }

  @override
  Future<void> close() async {}
}

Future<Result<FriendDuel>> _place(
  _FakeConnection db,
  Map<UserId, FriendDuelTeamId> placements,
) => PostgresFriendDuelRosterStore(
  db,
).placePlayers(duelId: _duelId, placements: placements, at: _at);

void main() {
  // NKtlg10e2
  test('a swap in a full room: all leave, then all join', () async {
    final db = _FakeConnection([_room(), _teams, _members()]);

    final result = await _place(db, {
      _user(2): _teamId(2),
      _user(8): _teamId(1),
    });

    expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.gathering);
    expect(db.transactions, 1);
    expect(db.sqls, [
      PostgresFriendDuelStore.lockSql,
      PostgresFriendDuelTeamStore.teamsSql,
      PostgresFriendDuelRosterStore.membersSql,
      PostgresFriendDuelRosterStore.leaveSql,
      PostgresFriendDuelRosterStore.leaveSql,
      PostgresFriendDuelTeamStore.joinSql,
      PostgresFriendDuelTeamStore.joinSql,
    ]);
    expect(db.parameters[5], {
      'id': _duelId.value,
      'user_id': _user(2).value,
      'team_id': _teamId(2).value,
      'at': _joined(2),
    });
  });

  test('a room waiting for the owner is locked', () async {
    final db = _FakeConnection([
      _room('awaiting_approval'),
      _teams,
      _members(),
    ]);

    final result = await _place(db, {_user(2): _teamId(2)});

    expect((result as Err<FriendDuel>).error.code, 'friend_duel.teams_locked');
    expect(db.sqls, [PostgresFriendDuelStore.lockSql]);
  });

  test('a gathering room keeps its status', () async {
    final db = _FakeConnection([_room(), _teams, _members(5)]);

    final result = await _place(db, {_user(2): _teamId(2)});

    expect(result, isA<Ok<FriendDuel>>());
    expect(db.sqls.skip(3), [
      PostgresFriendDuelRosterStore.leaveSql,
      PostgresFriendDuelTeamStore.joinSql,
    ]);
  });

  test('a player already there is not written', () async {
    final db = _FakeConnection([_room(), _teams, _members()]);

    final result = await _place(db, {_user(2): _teamId(1)});

    expect(result, isA<Ok<FriendDuel>>());
    expect(db.sqls, hasLength(3));
  });

  test('refusals under the lock write nothing', () async {
    final cases = <String, (Map<UserId, FriendDuelTeamId>, String)>{
      'friend_duel.leader_cannot_leave': ({_user(7): _teamId(1)}, 'gathering'),
      'friend_duel.not_member': ({_user(99): _teamId(1)}, 'gathering'),
      'friend_duel.team_not_found': ({_user(2): _teamId(9)}, 'gathering'),
      'friend_duel.team_full': ({_user(2): _teamId(2)}, 'gathering'),
      'friend_duel.teams_locked': ({_user(2): _teamId(2)}, 'running'),
    };
    for (final MapEntry(key: code, value: (placements, status))
        in cases.entries) {
      final db = _FakeConnection([_room(status), _teams, _members()]);

      final result = await _place(db, placements);

      expect((result as Err<FriendDuel>).error.code, code);
      expect(db.sqls.length, lessThanOrEqualTo(3), reason: code);
    }
  });

  test('a player who left the group is named by the database guard', () {
    expect(
      PostgresFriendDuelTeamStore.refusalOf(
        'friend_duel_members_in_group',
      )?.code,
      'friend_duel.not_group_member',
    );
  });
}
