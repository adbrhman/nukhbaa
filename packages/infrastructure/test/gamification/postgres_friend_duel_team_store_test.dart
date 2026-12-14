import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_store.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_team_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKtmd07
typedef _Rows = List<Map<String, dynamic>>;

const _duelId = FriendDuelId('d0000000-0000-4000-8000-000000000001');
const _group = GroupId('90000000-0000-4000-8000-000000000001');
const _owner = UserId('f0000000-0000-4000-8000-00000000000f');
final _at = DateTime.utc(2026, 12, 13, 9);

UserId _user(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

FriendDuelTeamId _teamId(int i) =>
    FriendDuelTeamId('e0000000-0000-4000-8000-00000000000$i');

/// A room of two teams of six, organized by user 1.
Map<String, dynamic> _room({String status = 'gathering'}) => {
  'id': _duelId.value,
  'group_id': _group.value,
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
};

Map<String, dynamic> _team(int i, int leader) => {
  'id': _teamId(i).value,
  'duel_id': _duelId.value,
  'leader_id': _user(leader).value,
  'name': 'Team $i',
  'slot': null,
  'created_at': _at,
};

/// [first] players in team 1 and [second] in team 2.
_Rows _rosters(int first, int second) => [
  for (var i = 1; i <= first + second; i++)
    {'team_id': _teamId(i <= first ? 1 : 2).value, 'user_id': _user(i).value},
];

/// Answers each query with the next scripted rows (none once they run out),
/// recording what was asked. The SQL itself needs a real database; the
/// schema it writes to is tested by `supabase/tests/0242`.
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

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

FriendDuelTeam _newTeam(int leader) => FriendDuelTeam.fromStored(
  id: _teamId(2),
  duelId: _duelId,
  leaderId: _user(leader),
  name: 'Flame',
  slot: null,
  createdAt: _at,
);

void main() {
  test('teamsOf and rostersOf read the rows', () async {
    final db = _FakeConnection([
      [_team(1, 1), _team(2, 7)],
      _rosters(6, 2),
    ]);
    final store = PostgresFriendDuelTeamStore(db);

    final teams = await store.teamsOf(_duelId);
    final rosters = await store.rostersOf(_duelId);

    expect((teams as Ok<List<FriendDuelTeam>>).value.map((t) => t.leaderId), [
      _user(1),
      _user(7),
    ]);
    final map = (rosters as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    expect(map[_teamId(1)], hasLength(6));
    expect(map[_teamId(2)], [_user(7), _user(8)]);
  });

  test('openTeam writes the team, its leader and the log in one '
      'transaction', () async {
    final db = _FakeConnection([
      [_room()],
    ]);

    final result = await PostgresFriendDuelTeamStore(db).openTeam(_newTeam(7));

    expect(result, isA<Ok<void>>());
    expect(db.transactions, 1);
    expect(db.sqls, [
      PostgresFriendDuelStore.lockSql,
      PostgresFriendDuelTeamStore.teamsSql,
      PostgresFriendDuelTeamStore.insertTeamSql,
      PostgresFriendDuelTeamStore.joinSql,
      PostgresFriendDuelStore.logSql,
    ]);
    expect(db.parameters.last['action'], 'joined');
  });

  test('openTeam keeps the last team for the organizer', () async {
    final db = _FakeConnection([
      [_room()],
      [_team(1, 3)],
    ]);

    final result = await PostgresFriendDuelTeamStore(db).openTeam(_newTeam(7));

    expect(_code(result), 'friend_duel.organizer_team_reserved');
    expect(db.sqls, hasLength(2));
  });

  // NKtlg10d2
  test('the last player leaves the room gathering', () async {
    final db = _FakeConnection([
      [_room()],
      [_team(1, 1), _team(2, 7)],
      _rosters(6, 5),
    ]);

    final result = await PostgresFriendDuelTeamStore(db).addTeamPlayer(
      duelId: _duelId,
      teamId: _teamId(2),
      userId: _user(12),
      at: _at,
    );

    expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.gathering);
    expect(db.sqls, isNot(contains(PostgresFriendDuelStore.statusSql)));
    expect(db.parameters.last['action'], 'joined');
  });

  test('startTeamRoom sends a full room to the review', () async {
    final db = _FakeConnection([
      [_room()],
      [_team(1, 1), _team(2, 7)],
      _rosters(6, 6),
      [_room(status: 'awaiting_approval')],
    ]);

    final result = await PostgresFriendDuelTeamStore(
      db,
    ).startTeamRoom(duelId: _duelId, by: _user(1), at: _at);

    expect(
      (result as Ok<FriendDuel>).value.status,
      FriendDuelStatus.awaitingApproval,
    );
    expect(db.transactions, 1);
    expect(db.sqls, [
      PostgresFriendDuelStore.lockSql,
      PostgresFriendDuelTeamStore.teamsSql,
      PostgresFriendDuelTeamStore.rostersSql,
      PostgresFriendDuelStore.statusSql,
      PostgresFriendDuelStore.logSql,
    ]);
    expect(db.parameters.last['action'], 'filled');
    expect(db.parameters.last['user_id'], _user(1).value);
  });

  test('startTeamRoom refuses a room not full or already started', () async {
    final short = _FakeConnection([
      [_room()],
      [_team(1, 1), _team(2, 7)],
      _rosters(6, 5),
    ]);
    final notFull = await PostgresFriendDuelTeamStore(
      short,
    ).startTeamRoom(duelId: _duelId, by: _user(1), at: _at);
    expect(_code(notFull), 'friend_duel.not_full');
    expect(short.sqls, hasLength(3));

    final waiting = _FakeConnection([
      [_room(status: 'awaiting_approval')],
    ]);
    final again = await PostgresFriendDuelTeamStore(
      waiting,
    ).startTeamRoom(duelId: _duelId, by: _user(1), at: _at);
    expect(_code(again), 'friend_duel.not_gathering');
    expect(waiting.sqls, hasLength(1));
  });

  test('a full team takes no player', () async {
    final db = _FakeConnection([
      [_room()],
      [_team(1, 1), _team(2, 7)],
      _rosters(6, 2),
    ]);

    final result = await PostgresFriendDuelTeamStore(db).addTeamPlayer(
      duelId: _duelId,
      teamId: _teamId(1),
      userId: _user(12),
      at: _at,
    );

    expect(_code(result), 'friend_duel.team_full');
    expect(db.sqls, hasLength(3));
  });

  test('removeTeamPlayer keeps the leader and reopens a full room', () async {
    final kept = _FakeConnection([
      [_room()],
      [_team(1, 1)],
    ]);
    final refused = await PostgresFriendDuelTeamStore(kept).removeTeamPlayer(
      duelId: _duelId,
      teamId: _teamId(1),
      userId: _user(1),
      at: _at,
    );
    expect(_code(refused), 'friend_duel.leader_cannot_leave');

    final db = _FakeConnection([
      [_room(status: 'awaiting_approval')],
      [_team(1, 1)],
      [
        {'user_id': _user(2).value},
      ],
      [_room()],
    ]);
    final result = await PostgresFriendDuelTeamStore(db).removeTeamPlayer(
      duelId: _duelId,
      teamId: _teamId(1),
      userId: _user(2),
      at: _at,
    );
    expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.gathering);
    expect(db.parameters.last['action'], 'left');
  });

  test('approveTeamRoom writes the seats, then the approval', () async {
    final db = _FakeConnection([
      [_room(status: 'awaiting_approval')],
      [_team(1, 1), _team(2, 7)],
      [],
      [],
      [_room(status: 'running')],
    ]);

    final result = await PostgresFriendDuelTeamStore(db).approveTeamRoom(
      duelId: _duelId,
      by: _owner,
      at: _at,
      seats: [
        FriendDuelTeamSeat(teamId: _teamId(2), slot: 0),
        FriendDuelTeamSeat(teamId: _teamId(1), slot: 1),
      ],
      turns: [1],
    );

    expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.running);
    expect(db.sqls, [
      PostgresFriendDuelStore.lockSql,
      PostgresFriendDuelTeamStore.teamsSql,
      PostgresFriendDuelTeamStore.slotSql,
      PostgresFriendDuelTeamStore.slotSql,
      PostgresFriendDuelStore.approveSql,
      PostgresFriendDuelStore.logSql,
    ]);
    expect(db.parameters[4]['turns'], '1');
  });

  test('approveTeamRoom refuses a draw of other teams', () async {
    final db = _FakeConnection([
      [_room(status: 'awaiting_approval')],
      [_team(1, 1), _team(2, 7)],
    ]);

    final result = await PostgresFriendDuelTeamStore(db).approveTeamRoom(
      duelId: _duelId,
      by: _owner,
      at: _at,
      seats: [FriendDuelTeamSeat(teamId: _teamId(1), slot: 0)],
      turns: [1],
    );

    expect(_code(result), 'friend_duel.players_changed');
  });

  // NKtmd08
  test('finishTeamRoom writes the champion team in one update', () async {
    final db = _FakeConnection([
      [_room(status: 'final')],
      [_team(1, 1), _team(2, 7)],
      [_room(status: 'finished')],
    ]);

    final result = await PostgresFriendDuelTeamStore(
      db,
    ).finishTeamRoom(duelId: _duelId, champion: _teamId(2));

    expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.finished);
    expect(db.transactions, 1);
    expect(db.sqls, [
      PostgresFriendDuelStore.lockSql,
      PostgresFriendDuelTeamStore.teamsSql,
      PostgresFriendDuelStore.finishTeamSql,
    ]);
    expect(db.parameters.last['team_id'], _teamId(2).value);
    expect(
      PostgresFriendDuelStore.finishTeamSql,
      contains('champion_team_id = @team_id::uuid'),
    );
  });

  test('finishTeamRoom refuses a room not in its final', () async {
    final db = _FakeConnection([
      [_room(status: 'running')],
    ]);

    final result = await PostgresFriendDuelTeamStore(
      db,
    ).finishTeamRoom(duelId: _duelId, champion: _teamId(2));

    expect(_code(result), 'friend_duel.not_in_final');
    expect(db.sqls, hasLength(1));
  });

  // NKtmd09d3
  test('championTeamOf reads the stored champion team', () async {
    final db = _FakeConnection([
      [
        {'champion_team_id': _teamId(2).value},
      ],
    ]);

    final result = await PostgresFriendDuelTeamStore(
      db,
    ).championTeamOf(_duelId);

    expect((result as Ok<FriendDuelTeamId?>).value, _teamId(2));
    expect(db.sqls, [PostgresFriendDuelTeamStore.championTeamSql]);
  });

  test('championTeamOf is null without one, and refuses a bad id', () async {
    final unset = _FakeConnection([
      [
        {'champion_team_id': null},
      ],
    ]);
    final bad = _FakeConnection([
      [
        {'champion_team_id': 'x'},
      ],
    ]);

    final none = await PostgresFriendDuelTeamStore(
      unset,
    ).championTeamOf(_duelId);
    final missing = await PostgresFriendDuelTeamStore(
      _FakeConnection(),
    ).championTeamOf(_duelId);
    final corrupt = await PostgresFriendDuelTeamStore(
      bad,
    ).championTeamOf(_duelId);

    expect((none as Ok<FriendDuelTeamId?>).value, isNull);
    expect((missing as Ok<FriendDuelTeamId?>).value, isNull);
    expect(_code(corrupt), 'friend_duel.row_corrupt');
  });

  test('the database refusals are typed', () {
    String? code(String name) =>
        PostgresFriendDuelTeamStore.refusalOf(name)?.code;

    expect(code('friend_duel_teams_name_uniq'), 'friend_duel.team_name_taken');
    expect(code('friend_duel_members_team_full'), 'friend_duel.team_full');
    expect(code('friend_duel_members_pkey'), 'friend_duel.already_member');
    expect(
      code('friend_duels_champion_is_team'),
      'friend_duel.champion_not_team',
    );
    expect(code('something_else'), isNull);
  });
}
