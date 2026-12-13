import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_friend_duel_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

typedef _Rows = List<Map<String, dynamic>>;

const _duelId = FriendDuelId('d0000000-0000-4000-8000-000000000001');
const _group = GroupId('90000000-0000-4000-8000-000000000001');
const _creator = UserId('a0000000-0000-4000-8000-000000000000');
const _owner = UserId('f0000000-0000-4000-8000-00000000000f');
final _at = DateTime.utc(2026, 12, 12, 9);

UserId _user(int i) => UserId('a0000000-0000-4000-8000-00000000000$i');

Map<String, dynamic> _row({
  String status = 'gathering',
  DateTime? suspendedAt,
  DateTime? deletedAt,
  int size = 10,
  String mode = 'individual',
  int? teamSize,
}) => {
  'id': _duelId.value,
  'group_id': _group.value,
  'creator_id': _creator.value,
  'name': 'Room',
  'size': size,
  'mode': mode,
  'team_size': teamSize,
  'status': status,
  'approved_by': null,
  'approved_at': null,
  'suspended_at': suspendedAt,
  'deleted_at': deletedAt,
  'created_at': _at,
};

_Rows _players(int count) => [
  for (var i = 0; i < count; i++) {'user_id': _user(i).value},
];

/// Answers each query with the next scripted rows (none once they run out),
/// recording what was asked. The SQL itself needs a real database; the
/// schema it writes to is tested by `supabase/tests/0235` and `0236`.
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

void main() {
  test('championOf reads the stored champion', () async {
    final db = _FakeConnection([
      [
        {'champion_id': _user(2).value},
      ],
    ]);

    final result = await PostgresFriendDuelStore(db).championOf(_duelId);

    expect((result as Ok<UserId?>).value, _user(2));
    expect(db.sqls, [PostgresFriendDuelStore.championSql]);
    expect(db.parameters.single, {'id': _duelId.value});
  });

  test('championOf is null without a champion or a room', () async {
    final unset = _FakeConnection([
      [
        {'champion_id': null},
      ],
    ]);
    final absent = _FakeConnection();

    final first = await PostgresFriendDuelStore(unset).championOf(_duelId);
    final second = await PostgresFriendDuelStore(absent).championOf(_duelId);

    expect((first as Ok<UserId?>).value, isNull);
    expect((second as Ok<UserId?>).value, isNull);
  });

  test('championOf refuses a stored value that is no user id', () async {
    final db = _FakeConnection([
      [
        {'champion_id': 'not-a-user'},
      ],
    ]);

    final result = await PostgresFriendDuelStore(db).championOf(_duelId);

    expect(_code(result), 'friend_duel.row_corrupt');
  });

  test('createWithCreator writes the room, its creator and the log in one '
      'transaction', () async {
    final db = _FakeConnection();
    final room = FriendDuel.create(
      id: _duelId,
      groupId: _group,
      creatorId: _creator,
      name: 'Room',
      size: 10,
      createdAt: _at,
    );

    final result = await PostgresFriendDuelStore(
      db,
    ).createWithCreator((room as Ok<FriendDuel>).value);

    expect(result, isA<Ok<void>>());
    expect(db.transactions, 1);
    expect(db.sqls, [
      PostgresFriendDuelStore.insertSql,
      PostgresFriendDuelStore.joinSql,
      PostgresFriendDuelStore.logSql,
    ]);
    expect(db.parameters.last['action'], 'created');
  });

  test('createWithCreator of a team room seats nobody yet', () async {
    final db = _FakeConnection();
    final room = FriendDuel.create(
      id: _duelId,
      groupId: _group,
      creatorId: _creator,
      name: 'Room',
      size: 24,
      createdAt: _at,
      mode: FriendDuelMode.teams,
      teamSize: 6,
    );

    final result = await PostgresFriendDuelStore(
      db,
    ).createWithCreator((room as Ok<FriendDuel>).value);

    expect(result, isA<Ok<void>>());
    expect(db.sqls, [
      PostgresFriendDuelStore.insertSql,
      PostgresFriendDuelStore.logSql,
    ]);
    expect(db.parameters.first['mode'], 'teams');
    expect(db.parameters.first['team_size'], 6);
  });

  test('findById reads a team room', () async {
    final db = _FakeConnection([
      [_row(size: 24, mode: 'teams', teamSize: 6)],
    ]);

    final result = await PostgresFriendDuelStore(db).findById(_duelId);

    final room = (result as Ok<FriendDuel?>).value!;
    expect(room.mode, FriendDuelMode.teams);
    expect(room.teamSize, 6);
    expect(room.roundCount, 3);
  });

  test('findById refuses an unreadable room shape', () async {
    for (final row in [
      _row(mode: 'squads'),
      _row(mode: 'teams'),
      _row(teamSize: 6),
    ]) {
      final db = _FakeConnection([
        [row],
      ]);

      final result = await PostgresFriendDuelStore(db).findById(_duelId);

      expect(_code(result), 'friend_duel.row_corrupt');
    }
  });

  test('the last seat fills the room and logs it', () async {
    final db = _FakeConnection([
      [_row()],
      [],
      [],
      [
        {'member_count': 10},
      ],
      [_row(status: 'awaiting_approval')],
    ]);

    final result = await PostgresFriendDuelStore(
      db,
    ).addPlayer(duelId: _duelId, userId: _user(9), at: _at);

    expect(
      (result as Ok<FriendDuel>).value.status,
      FriendDuelStatus.awaitingApproval,
    );
    expect(db.sqls.first, PostgresFriendDuelStore.lockSql);
    expect(
      [
        for (final p in db.parameters)
          if (p.containsKey('action')) p['action'],
      ],
      ['joined', 'filled'],
    );
  });

  test('a seat is refused under the lock without writing', () async {
    final cases = <String, _Rows>{
      'friend_duel.not_found': [],
      'friend_duel.suspended': [_row(suspendedAt: _at)],
      'friend_duel.not_gathering': [_row(status: 'running')],
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      final db = _FakeConnection([value]);

      final result = await PostgresFriendDuelStore(
        db,
      ).addPlayer(duelId: _duelId, userId: _user(1), at: _at);

      expect(_code(result), key);
      expect(db.sqls, [PostgresFriendDuelStore.lockSql]);
    }
  });

  test('leaving a full room reopens it; a stranger is not a member', () async {
    final db = _FakeConnection([
      [_row(status: 'awaiting_approval')],
      [
        {'user_id': _user(1).value},
      ],
      [_row()],
    ]);

    final left = await PostgresFriendDuelStore(
      db,
    ).removePlayer(duelId: _duelId, userId: _user(1), at: _at);

    expect((left as Ok<FriendDuel>).value.status, FriendDuelStatus.gathering);
    expect(db.parameters.last['action'], 'left');

    final other = _FakeConnection([
      [_row()],
      [],
    ]);
    final refused = await PostgresFriendDuelStore(
      other,
    ).removePlayer(duelId: _duelId, userId: _user(1), at: _at);
    expect(_code(refused), 'friend_duel.not_member');
  });

  final seats = [
    for (var i = 0; i < 10; i++) H2hDrawSeat(userId: _user(i), slot: i),
  ];
  const turns = [3, 1, 2, 4, 5, 6, 7, 8, 9];

  test('approve writes every seat, then the room, then the log', () async {
    final db = _FakeConnection([
      [_row(status: 'awaiting_approval')],
      _players(10),
      for (var i = 0; i < 10; i++) [],
      [_row(status: 'running')],
    ]);

    final result = await PostgresFriendDuelStore(
      db,
    ).approve(duelId: _duelId, by: _owner, at: _at, seats: seats, turns: turns);

    expect(result, isA<Ok<FriendDuel>>());
    expect(db.transactions, 1);
    expect(
      db.sqls.sublist(2, 12),
      everyElement(PostgresFriendDuelStore.slotSql),
    );
    expect(db.sqls[12], PostgresFriendDuelStore.approveSql);
    expect(db.parameters[12]['turns'], '3,1,2,4,5,6,7,8,9');
    expect(db.parameters.last['action'], 'approved');
  });

  test('approve writes nothing when the players changed', () async {
    final db = _FakeConnection([
      [_row(status: 'awaiting_approval')],
      _players(9),
    ]);

    final result = await PostgresFriendDuelStore(
      db,
    ).approve(duelId: _duelId, by: _owner, at: _at, seats: seats, turns: turns);

    expect(_code(result), 'friend_duel.players_changed');
    expect(db.sqls, hasLength(2));
  });

  test('cancel and reject move the status and log the same word', () async {
    final cancelled = _FakeConnection([
      [_row()],
      [_row(status: 'cancelled')],
    ]);
    await PostgresFriendDuelStore(
      cancelled,
    ).cancel(duelId: _duelId, userId: _creator, at: _at);
    expect(cancelled.parameters[1]['status'], 'cancelled');
    expect(cancelled.parameters.last['action'], 'cancelled');

    final rejected = _FakeConnection([
      [_row(status: 'awaiting_approval')],
      [_row(status: 'rejected')],
    ]);
    await PostgresFriendDuelStore(
      rejected,
    ).reject(duelId: _duelId, by: _owner, at: _at);
    expect(rejected.parameters.last['action'], 'rejected');
  });

  test('suspend, resume and delete write and refuse', () async {
    final suspend = _FakeConnection([
      [_row(status: 'running')],
      [_row(status: 'running', suspendedAt: _at)],
    ]);
    await PostgresFriendDuelStore(
      suspend,
    ).suspend(duelId: _duelId, by: _owner, at: _at);
    expect(suspend.parameters.last['action'], 'suspended');

    final resume = _FakeConnection([
      [_row(status: 'running', suspendedAt: _at)],
      [_row(status: 'running')],
    ]);
    await PostgresFriendDuelStore(
      resume,
    ).resume(duelId: _duelId, by: _owner, at: _at);
    expect(resume.parameters.last['action'], 'resumed');

    final delete = _FakeConnection([
      [_row(status: 'finished')],
      [_row(status: 'finished', deletedAt: _at)],
    ]);
    await PostgresFriendDuelStore(
      delete,
    ).delete(duelId: _duelId, by: _owner, at: _at);
    expect(delete.parameters.last['action'], 'deleted');

    final gone = PostgresFriendDuelStore(
      _FakeConnection([
        [_row(deletedAt: _at)],
      ]),
    );
    expect(
      _code(await gone.delete(duelId: _duelId, by: _owner, at: _at)),
      'friend_duel.deleted',
    );
  });

  test('the lists map rows; a corrupt row is an error', () async {
    final listed = await PostgresFriendDuelStore(
      _FakeConnection([
        [
          {..._row(), 'member_count': 4, 'viewer_seated': true},
        ],
      ]),
    ).listByGroup(groupId: _group, viewer: _creator);
    final room = (listed as Ok<List<FriendDuelListing>>).value.single;
    expect(room.memberCount, 4);
    expect(room.viewerSeated, isTrue);

    final all = await PostgresFriendDuelStore(
      _FakeConnection([
        [
          {..._row(), 'group_name': 'Group', 'member_count': 4},
        ],
      ]),
    ).listAll();
    expect(
      (all as Ok<List<FriendDuelOverview>>).value.single.groupName,
      'Group',
    );

    final corrupt = await PostgresFriendDuelStore(
      _FakeConnection([
        [_row(status: 'unknown')],
      ]),
    ).findById(_duelId);
    expect(_code(corrupt), 'friend_duel.row_corrupt');
  });

  test('startFinal and finish move a room, finish with its champion', () async {
    final start = _FakeConnection([
      [_row(status: 'running')],
      [_row(status: 'final')],
    ]);
    final started = await PostgresFriendDuelStore(
      start,
    ).startFinal(duelId: _duelId);
    expect(
      (started as Ok<FriendDuel>).value.status,
      FriendDuelStatus.finalMatch,
    );
    expect(start.parameters.last['status'], 'final');
    expect(start.transactions, 1);

    final end = _FakeConnection([
      [_row(status: 'final')],
      [_row(status: 'finished')],
    ]);
    await PostgresFriendDuelStore(
      end,
    ).finish(duelId: _duelId, champion: _user(1));
    expect(end.sqls, [
      PostgresFriendDuelStore.lockSql,
      PostgresFriendDuelStore.finishSql,
    ]);
    expect(end.parameters.last['user_id'], _user(1).value);
  });

  test('a room in another state is not moved on', () async {
    PostgresFriendDuelStore store(Map<String, dynamic> row) =>
        PostgresFriendDuelStore(
          _FakeConnection([
            [row],
          ]),
        );

    expect(
      _code(await store(_row(status: 'final')).startFinal(duelId: _duelId)),
      'friend_duel.not_running',
    );
    expect(
      _code(
        await store(
          _row(status: 'running'),
        ).finish(duelId: _duelId, champion: _user(1)),
      ),
      'friend_duel.not_in_final',
    );
    expect(
      _code(
        await store(
          _row(status: 'running', suspendedAt: _at),
        ).startFinal(duelId: _duelId),
      ),
      'friend_duel.suspended',
    );
  });

  test('the rooms to advance and the champion of a listed room', () async {
    final rooms = await PostgresFriendDuelStore(
      _FakeConnection([
        [_row(status: 'running'), _row(status: 'final')],
      ]),
    ).listToAdvance();
    expect((rooms as Ok<List<FriendDuel>>).value, hasLength(2));

    final listed = await PostgresFriendDuelStore(
      _FakeConnection([
        [
          {
            ..._row(status: 'finished'),
            'member_count': 10,
            'viewer_seated': true,
            'champion_id': _user(2).value,
          },
        ],
      ]),
    ).listByGroup(groupId: _group, viewer: _creator);
    expect(
      (listed as Ok<List<FriendDuelListing>>).value.single.championId,
      _user(2),
    );
  });

  // NKtmd09d5
  test('the lists read the champion team that came with the room', () async {
    const teamId = FriendDuelTeamId('e0000000-0000-4000-8000-000000000001');
    final teamRoom = {
      ..._row(status: 'finished', size: 12, mode: 'teams', teamSize: 6),
      'champion_team_id': teamId.value,
      'champion_team_name': 'Falcons',
    };

    final listed = await PostgresFriendDuelStore(
      _FakeConnection([
        [
          {...teamRoom, 'member_count': 12, 'viewer_seated': true},
        ],
      ]),
    ).listByGroup(groupId: _group, viewer: _creator);
    final room = (listed as Ok<List<FriendDuelListing>>).value.single;
    expect(room.championTeamId, teamId);
    expect(room.championTeamName, 'Falcons');
    expect(room.championId, isNull);

    final all = await PostgresFriendDuelStore(
      _FakeConnection([
        [
          {...teamRoom, 'group_name': 'Group', 'member_count': 12},
        ],
      ]),
    ).listAll();
    final overview = (all as Ok<List<FriendDuelOverview>>).value.single;
    expect(overview.championTeamId, teamId);
    expect(overview.championTeamName, 'Falcons');

    // A room with no champion team has neither.
    final plain = await PostgresFriendDuelStore(
      _FakeConnection([
        [
          {..._row(), 'member_count': 4, 'viewer_seated': false},
        ],
      ]),
    ).listByGroup(groupId: _group, viewer: _creator);
    final solo = (plain as Ok<List<FriendDuelListing>>).value.single;
    expect(solo.championTeamId, isNull);
    expect(solo.championTeamName, isNull);

    // An id with no name, or that is no team id, is a corrupt row.
    for (final bad in [
      {...teamRoom, 'champion_team_name': null},
      {...teamRoom, 'champion_team_id': 'not-a-team'},
    ]) {
      final result = await PostgresFriendDuelStore(
        _FakeConnection([
          [
            {...bad, 'member_count': 12, 'viewer_seated': true},
          ],
        ]),
      ).listByGroup(groupId: _group, viewer: _creator);
      expect(_code(result), 'friend_duel.row_corrupt');
    }

    // The name comes in the same read, and the grouped query stays valid.
    expect(PostgresFriendDuelStore.listAllSql, contains('friend_duel_teams'));
    expect(
      PostgresFriendDuelStore.listByGroupSql,
      allOf(contains('friend_duel_teams'), contains('GROUP BY d.id, ct.id')),
    );
  });

  test('each database refusal has its typed error', () {
    const codes = {
      'friend_duels_one_open_per_creator': 'friend_duel.creator_has_open_room',
      'friend_duels_creator_in_group': 'friend_duel.not_group_member',
      'friend_duel_members_in_group': 'friend_duel.not_group_member',
      'friend_duel_members_while_gathering': 'friend_duel.not_gathering',
      'friend_duel_members_room_full': 'friend_duel.room_full',
      'friend_duel_members_pkey': 'friend_duel.already_member',
      'friend_duels_champion_is_player': 'friend_duel.champion_not_player',
    };
    for (final MapEntry(:key, :value) in codes.entries) {
      expect(PostgresFriendDuelStore.refusalOf(key)?.code, value);
    }
    expect(PostgresFriendDuelStore.refusalOf('other'), isNull);
  });
}
