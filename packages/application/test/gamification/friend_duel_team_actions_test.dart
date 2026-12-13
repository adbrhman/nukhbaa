import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtmd05
String _u(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

String _t(int n) => 'cccccccc-0000-0000-0000-${n.toString().padLeft(12, '0')}';

final _organizer = _u(1);
final _leader = _u(2);
final _player = _u(3);
final _other = _u(4);
final _stranger = _u(99);
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';

/// Two teams of six.
FriendDuel _room({FriendDuelMode mode = FriendDuelMode.teams}) {
  final teams = mode == FriendDuelMode.teams;
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_organizer),
    name: 'Cup',
    size: teams ? 12 : 10,
    createdAt: DateTime.utc(2026, 7, 1),
    mode: mode,
    teamSize: teams ? 6 : null,
  );
  return (created as Ok<FriendDuel>).value;
}

final class _Teams implements FriendDuelTeamStore {
  _Teams(this.rooms);

  // NKtmd06: the draw's methods are tested in the team review test.
  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  final InMemoryFriendDuelStore rooms;
  final List<FriendDuelTeam> teams = [];

  /// Player id to team id.
  final Map<String, String> seats = {};

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok([...teams]);

  @override
  Future<Result<void>> openTeam(FriendDuelTeam team) async {
    teams.add(team);
    seats[team.leaderId.value] = team.id.value;
    return const Result.ok(null);
  }

  @override
  Future<Result<FriendDuel>> addTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  }) async {
    seats[userId.value] = teamId.value;
    var room = rooms.rooms.single;
    if (seats.length == room.size) {
      room = (room.markFull() as Ok<FriendDuel>).value;
      rooms.rooms[0] = room;
    }
    return Result.ok(room);
  }

  @override
  Future<Result<FriendDuel>> removeTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  }) async {
    seats.remove(userId.value);
    return Result.ok(rooms.rooms.single);
  }
}

final class _Owners implements OwnerNotices {
  final List<String> told = [];

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async {
    told.add(body);
    return const Result.ok(null);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

({
  OpenFriendDuelTeam open,
  AddFriendDuelTeamMember add,
  RemoveFriendDuelTeamMember remove,
  InMemoryFriendDuelStore rooms,
  _Teams teams,
  _Owners owners,
})
_harness({FriendDuel? room}) {
  final groups = InMemoryGroupRepository();
  for (var i = 1; i <= 20; i++) {
    final membership = GroupMembership.join(
      id: GroupMembershipId(_t(100 + i)),
      groupId: const GroupId(_groupId),
      userId: UserId(_u(i)),
      joinedAt: DateTime.utc(2026, 7, 1),
    );
    groups.seedMembership((membership as Ok<GroupMembership>).value);
  }
  final rooms = InMemoryFriendDuelStore()..rooms.add(room ?? _room());
  final teams = _Teams(rooms);
  final owners = _Owners();
  return (
    open: OpenFriendDuelTeam(
      groups: groups,
      rooms: rooms,
      teams: teams,
      idGenerator: FakeIdGenerator([for (var i = 1; i <= 9; i++) _t(i)]),
      clock: FakeClock(),
    ),
    add: AddFriendDuelTeamMember(
      groups: groups,
      rooms: rooms,
      teams: teams,
      clock: FakeClock(),
      owners: owners,
    ),
    remove: RemoveFriendDuelTeamMember(
      groups: groups,
      rooms: rooms,
      teams: teams,
      clock: FakeClock(),
    ),
    rooms: rooms,
    teams: teams,
    owners: owners,
  );
}

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  group('OpenFriendDuelTeam', () {
    test('a member opens a team and is seated as its leader', () async {
      final h = _harness();
      final result = await h.open.call(
        principal: principalUser(userId: _leader),
        duelId: _duelId,
        name: '  Flame ',
      );
      final team = (result as Ok<FriendDuelTeam>).value;
      expect(team.name, 'Flame');
      expect(team.leaderId.value, _leader);
      expect(h.teams.seats, {_leader: team.id.value});
    });

    test('one team per leader, and the last one is the organizer', () async {
      final h = _harness();
      Future<Result<FriendDuelTeam>> open(String user, String name) =>
          h.open.call(
            principal: principalUser(userId: user),
            duelId: _duelId,
            name: name,
          );
      await open(_leader, 'Flame');
      expect(
        _code(await open(_leader, 'Again')),
        'friend_duel.already_leads_team',
      );
      expect(
        _code(await open(_other, 'Late')),
        'friend_duel.organizer_team_reserved',
      );
      expect(await open(_organizer, 'Home'), isA<Ok<FriendDuelTeam>>());
      expect(_code(await open(_other, 'Late')), 'friend_duel.teams_full');
    });

    test('refuses a stranger, an individual room and a blank name', () async {
      final h = _harness();
      expect(
        _code(
          await h.open.call(
            principal: principalUser(userId: _stranger),
            duelId: _duelId,
            name: 'Flame',
          ),
        ),
        'friend_duel.not_found',
      );
      expect(
        _code(
          await h.open.call(
            principal: principalUser(userId: _leader),
            duelId: _duelId,
            name: '  ',
          ),
        ),
        'friend_duel.team_name_empty',
      );
      final solo = _harness(room: _room(mode: FriendDuelMode.individual));
      expect(
        _code(
          await solo.open(
            principal: principalUser(userId: _leader),
            duelId: _duelId,
            name: 'Flame',
          ),
        ),
        'friend_duel.not_team_room',
      );
    });
  });

  group('AddFriendDuelTeamMember', () {
    Future<Result<FriendDuel>> add(
      AddFriendDuelTeamMember useCase,
      String by,
      int team,
      String user,
    ) => useCase(
      principal: principalUser(userId: by),
      duelId: _duelId,
      teamId: _t(team),
      userId: user,
    );

    test('only the leader adds, and only members of the group', () async {
      final h = _harness();
      await h.open.call(
        principal: principalUser(userId: _leader),
        duelId: _duelId,
        name: 'Flame',
      );
      expect(
        _code(await add(h.add, _other, 1, _player)),
        'friend_duel.not_team_leader',
      );
      expect(
        _code(await add(h.add, _leader, 1, _stranger)),
        'friend_duel.not_group_member',
      );
      expect(
        _code(await add(h.add, _leader, 1, _organizer)),
        'friend_duel.organizer_leads_own_team',
      );
      expect(
        _code(await add(h.add, _leader, 8, _player)),
        'friend_duel.team_not_found',
      );
      expect(await add(h.add, _leader, 1, _player), isA<Ok<FriendDuel>>());
      expect(h.teams.seats[_player], _t(1));
      expect(h.owners.told, isEmpty);
    });

    test('the last player fills the room and tells the owners', () async {
      final h = _harness();
      await h.open.call(
        principal: principalUser(userId: _organizer),
        duelId: _duelId,
        name: 'Home',
      );
      await h.open.call(
        principal: principalUser(userId: _leader),
        duelId: _duelId,
        name: 'Flame',
      );
      for (var i = 3; i <= 7; i++) {
        await add(h.add, _organizer, 1, _u(i));
      }
      for (var i = 8; i <= 12; i++) {
        await add(h.add, _leader, 2, _u(i));
      }
      expect(h.rooms.rooms.single.status, FriendDuelStatus.awaitingApproval);
      expect(h.owners.told, hasLength(1));
      expect(
        _code(await add(h.add, _leader, 2, _u(13))),
        'friend_duel.not_gathering',
      );
    });
  });

  group('RemoveFriendDuelTeamMember', () {
    Future<Result<FriendDuel>> remove(
      RemoveFriendDuelTeamMember useCase,
      String by,
      String user,
    ) => useCase(
      principal: principalUser(userId: by),
      duelId: _duelId,
      teamId: _t(1),
      userId: user,
    );

    Future<void> seed(_Teams teams) async {
      final team = FriendDuelTeam.create(
        id: FriendDuelTeamId(_t(1)),
        duelId: const FriendDuelId(_duelId),
        leaderId: UserId(_leader),
        name: 'Flame',
        createdAt: DateTime.utc(2026, 7, 2),
      );
      await teams.openTeam((team as Ok<FriendDuelTeam>).value);
      teams.seats[_player] = _t(1);
    }

    test('the leader removes a player, never themselves', () async {
      final h = _harness();
      await seed(h.teams);
      expect(
        _code(await remove(h.remove, _other, _player)),
        'friend_duel.not_team_leader',
      );
      expect(
        _code(await remove(h.remove, _leader, _leader)),
        'friend_duel.leader_cannot_leave',
      );
      expect(await remove(h.remove, _leader, _player), isA<Ok<FriendDuel>>());
      expect(h.teams.seats.containsKey(_player), isFalse);
    });

    test('a player leaves on their own', () async {
      final h = _harness();
      await seed(h.teams);
      expect(await remove(h.remove, _player, _player), isA<Ok<FriendDuel>>());
      expect(h.teams.seats.containsKey(_player), isFalse);
    });

    test('no one leaves a running room', () async {
      final full = (_room().markFull() as Ok<FriendDuel>).value;
      final running = full.approve(
        by: UserId(_u(20)),
        at: DateTime.utc(2026, 7, 3),
      );
      final h = _harness(room: (running as Ok<FriendDuel>).value);
      await seed(h.teams);
      expect(
        _code(await remove(h.remove, _player, _player)),
        'friend_duel.not_leavable',
      );
    });
  });
}
