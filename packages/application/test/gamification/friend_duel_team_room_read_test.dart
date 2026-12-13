import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _teamId = '51515151-5151-5151-5151-515151515151';
const _otherTeamId = '52525252-5252-5252-5252-525252525252';
const _groupOnly = 'dddddddd-0000-0000-0000-000000000001';
const _stranger = 'cccccccc-0000-0000-0000-000000000001';

/// Player [n]: 1 organizes the room and leads the first team.
String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

/// A room of two teams of six.
FriendDuel _teamRoom() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_p(1)),
    name: 'Friday Cup',
    size: 12,
    createdAt: DateTime.utc(2026, 12, 10),
    mode: FriendDuelMode.teams,
    teamSize: 6,
  );
  return (created as Ok<FriendDuel>).value;
}

FriendDuel _individualRoom() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_p(1)),
    name: 'Friday Duel',
    size: 10,
    createdAt: DateTime.utc(2026, 12, 10),
  );
  return (created as Ok<FriendDuel>).value;
}

FriendDuelTeam _team(String id, String leader, String name) =>
    FriendDuelTeam.fromStored(
      id: FriendDuelTeamId(id),
      duelId: const FriendDuelId(_duelId),
      leaderId: UserId(leader),
      name: name,
      slot: null,
      createdAt: DateTime.utc(2026, 12, 11),
    );

/// The two reads of a team room's page; anything else is unexpected.
final class _Teams implements FriendDuelTeamStore {
  final List<FriendDuelTeam> teams = <FriendDuelTeam>[];
  final Map<FriendDuelTeamId, List<UserId>> rosters =
      <FriendDuelTeamId, List<UserId>>{};
  AppError? failTeams;
  AppError? failRosters;
  int reads = 0;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async {
    reads++;
    final AppError? failure = failTeams;
    return failure != null ? Result.err(failure) : Result.ok(teams);
  }

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async {
    reads++;
    final AppError? failure = failRosters;
    return failure != null ? Result.err(failure) : Result.ok(rosters);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// A room that is not approved has no sheet to read.
final class _NoSheets implements FriendDuelSheetReader {
  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async => Result.ok({
    for (final id in userIds)
      id: WeeklyLeagueMemberProfile(displayName: 'name ${id.value}'),
  });
}

// NKtmd09d1
/// `GetFriendDuel` over a team room the owner has not approved: players 1 and
/// 2 are in the first team, player 3 leads the second. Player 2 and
/// [_groupOnly] are in the group.
void main() {
  late InMemoryFriendDuelStore store;
  late InMemoryGroupRepository groups;
  late _Teams teams;

  setUp(() {
    store = InMemoryFriendDuelStore()..rooms.add(_teamRoom());
    store.players[_duelId] = <String>[_p(1), _p(2), _p(3)];
    groups = InMemoryGroupRepository();
    for (final entry in <String, int>{_p(2): 1, _groupOnly: 2}.entries) {
      final membership = GroupMembership.join(
        id: GroupMembershipId(
          '22222222-2222-2222-2222-22222222222${entry.value}',
        ),
        groupId: const GroupId(_groupId),
        userId: UserId(entry.key),
        joinedAt: DateTime.utc(2026, 12, 1),
      );
      groups.seedMembership((membership as Ok<GroupMembership>).value);
    }
    teams = _Teams()
      ..teams.add(_team(_teamId, _p(1), 'Falcons'))
      ..teams.add(_team(_otherTeamId, _p(3), 'Wolves'))
      ..rosters[const FriendDuelTeamId(_teamId)] = <UserId>[
        UserId(_p(1)),
        UserId(_p(2)),
      ]
      ..rosters[const FriendDuelTeamId(_otherTeamId)] = <UserId>[UserId(_p(3))];
  });

  Future<Result<FriendDuelReading>> read(
    String userId, {
    bool withTeamStore = true,
  }) =>
      GetFriendDuel(
        store: store,
        teams: withTeamStore ? teams : null,
        sheets: _NoSheets(),
        groups: groups,
        profiles: _Profiles(),
        clock: FakeClock(DateTime.utc(2026, 12, 13)),
      ).call(
        principal: principalUser(userId: userId),
        duelId: _duelId,
      );

  FriendDuelReading ok(Result<FriendDuelReading> result) =>
      (result as Ok<FriendDuelReading>).value;

  String code(Result<FriendDuelReading> result) =>
      (result as Err<FriendDuelReading>).error.code;

  test('a gathering team room carries its teams and their players', () async {
    final reading = ok(await read(_p(2)));

    expect(reading.teams.map((t) => t.name), ['Falcons', 'Wolves']);
    expect(reading.members, [UserId(_p(1)), UserId(_p(2)), UserId(_p(3))]);
    expect(reading.playerTeams, {
      UserId(_p(1)): const FriendDuelTeamId(_teamId),
      UserId(_p(2)): const FriendDuelTeamId(_teamId),
      UserId(_p(3)): const FriendDuelTeamId(_otherTeamId),
    });
    expect(reading.isMember, isTrue);
    expect(reading.placings, isEmpty);
    expect(reading.rounds, isEmpty);
  });

  test('a team room waiting for the owner carries them too', () async {
    store.rooms
      ..clear()
      ..add((_teamRoom().markFull() as Ok<FriendDuel>).value);

    final reading = ok(await read(_groupOnly));

    expect(reading.teams, hasLength(2));
    expect(reading.isMember, isFalse);
  });

  test('a room with no team yet has no player', () async {
    store.players[_duelId] = <String>[];
    teams.teams.clear();
    teams.rosters.clear();

    final reading = ok(await read(_groupOnly));

    expect(reading.teams, isEmpty);
    expect(reading.playerTeams, isEmpty);
    expect(reading.members, isEmpty);
    expect(reading.isMember, isFalse);
  });

  test('a player who left the group still reads the teams', () async {
    final reading = ok(await read(_p(3)));

    expect(reading.isMember, isTrue);
    expect(reading.teams, hasLength(2));
  });

  test('a stranger learns nothing and no team is read', () async {
    expect(code(await read(_stranger)), 'friend_duel.not_found');
    expect(teams.reads, 0);
  });

  test('an individual room reads no team', () async {
    store.rooms
      ..clear()
      ..add(_individualRoom());

    final reading = ok(await read(_p(2), withTeamStore: false));

    expect(reading.teams, isEmpty);
    expect(reading.playerTeams, isEmpty);
    expect(teams.reads, 0);
  });

  test('a failed read of the teams or their players passes through', () async {
    const AppError down = AppError.transient('db.down', 'the database is down');
    teams.failTeams = down;
    expect(code(await read(_p(2))), 'db.down');

    teams
      ..failTeams = null
      ..failRosters = down;
    expect(code(await read(_p(2))), 'db.down');
  });

  test('a team room without a team store is refused', () async {
    expect(
      code(await read(_p(2), withTeamStore: false)),
      'friend_duel.teams_unavailable',
    );
  });
}
