import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/index.dart' as duels_route;
// ignore: always_use_package_imports
import '../../routes/owner/friend-duels/index.dart' as owner_duels_route;
import 'competition_route_harness.dart';

// NKtmd09d5
const _teamRoomId = '12121212-1212-1212-1212-121212121212';
const _soloRoomId = '13131313-1313-1313-1313-131313131313';
const _teamId = '51515151-5151-5151-5151-515151515151';

/// The two reads the lists make.
final class _Store implements FriendDuelStore {
  List<FriendDuelListing> listings = <FriendDuelListing>[];
  List<FriendDuelOverview> overviews = <FriendDuelOverview>[];

  @override
  Future<Result<List<FriendDuelListing>>> listByGroup({
    required GroupId groupId,
    required UserId viewer,
  }) async => Result.ok(listings);

  @override
  Future<Result<List<FriendDuelOverview>>> listAll() async =>
      Result.ok(overviews);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// Only the creator and the individual champion have a profile: the champion
/// team's name cannot come from here.
final class _Profiles implements WeeklyLeagueProfileReader {
  final List<List<UserId>> asked = <List<UserId>>[];

  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async {
    asked.add(userIds);
    // Not const: a UserId overrides ==, so it cannot key a const map.
    return Result.ok(<UserId, WeeklyLeagueMemberProfile>{
      const UserId(kOwnerUserId): const WeeklyLeagueMemberProfile(
        displayName: 'Creator',
      ),
      const UserId(kMemberUserId): const WeeklyLeagueMemberProfile(
        displayName: 'Champion',
      ),
    });
  }
}

/// The owner seat is the harness admin.
final class _Seats implements OwnerNotices {
  const _Seats();

  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(kAdminId));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(user == const UserId(kAdminId));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

FriendDuel _finished(String id, {required bool teams}) => FriendDuel.fromStored(
  id: FriendDuelId(id),
  groupId: const GroupId(kGroupId),
  creatorId: const UserId(kOwnerUserId),
  name: 'Room $id',
  size: teams ? 12 : 10,
  status: FriendDuelStatus.finished,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: null,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 10),
  mode: teams ? FriendDuelMode.teams : FriendDuelMode.individual,
  teamSize: teams ? 6 : null,
);

Map<String, Object?> _map(Object? raw) => raw! as Map<String, Object?>;

/// GET `/groups/{id}/duels` and GET `/owner/friend-duels` through the real
/// use-cases and the wire mapper: a finished team room names its champion
/// team, a finished individual room still names its champion player.
void main() {
  late _Store store;
  late _Profiles profiles;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store();
    profiles = _Profiles();
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
  });

  CompositionRoot root() => CompositionRoot.forTesting(
    listFriendDuels: ListFriendDuels(groups: groups, store: store),
    createFriendDuel: CreateFriendDuel(
      groups: groups,
      store: store,
      idGenerator: ScriptedIdGenerator(['unused']),
      clock: FixedClock(DateTime.utc(2026, 12, 13)),
    ),
    listAllFriendDuels: ListAllFriendDuels(
      store: store,
      owners: const _Seats(),
    ),
    friendDuelProfiles: profiles,
  );

  test("a member's list names the champion team of a team room", () async {
    store.listings = [
      FriendDuelListing(
        duel: _finished(_teamRoomId, teams: true),
        memberCount: 12,
        viewerSeated: true,
        championTeamId: const FriendDuelTeamId(_teamId),
        championTeamName: 'Falcons',
      ),
      FriendDuelListing(
        duel: _finished(_soloRoomId, teams: false),
        memberCount: 10,
        viewerSeated: false,
        championId: const UserId(kMemberUserId),
      ),
    ];

    final response = await duels_route.onRequest(
      wireContext(
        root: root(),
        principal: memberPrincipal(),
        method: HttpMethod.get,
      ),
      kGroupId,
    );

    expect(response.statusCode, HttpStatus.ok);
    final rooms = ((await decodeBody(response))['duels']! as List<Object?>)
        .map(_map)
        .toList();
    final team = rooms.first;
    expect(team['id'], _teamRoomId);
    expect(team['mode'], 'teams');
    expect(team['champion_team_id'], _teamId);
    expect(team['champion_team_name'], 'Falcons');
    expect(team.containsKey('champion_user_id'), isFalse);
    expect(team.containsKey('champion_name'), isFalse);
    final solo = rooms.last;
    expect(solo['champion_user_id'], kMemberUserId);
    expect(solo['champion_name'], 'Champion');
    expect(solo.containsKey('champion_team_id'), isFalse);
    expect(solo.containsKey('champion_team_name'), isFalse);
    // The team's name came with the room: only the creator and the
    // individual champion were looked up.
    expect(profiles.asked.single, [
      const UserId(kOwnerUserId),
      const UserId(kMemberUserId),
    ]);
  });

  test("the owner's list names the champion team of a team room", () async {
    store.overviews = [
      FriendDuelOverview(
        duel: _finished(_teamRoomId, teams: true),
        groupName: 'Group',
        memberCount: 12,
        championTeamId: const FriendDuelTeamId(_teamId),
        championTeamName: 'Falcons',
      ),
    ];

    final response = await owner_duels_route.onRequest(
      wireContext(
        root: root(),
        principal: adminPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.ok);
    final entry = _map(
      ((await decodeBody(response))['duels']! as List<Object?>).single,
    );
    final duel = _map(entry['duel']);
    expect(duel['status'], 'finished');
    expect(duel['champion_team_id'], _teamId);
    expect(duel['champion_team_name'], 'Falcons');
    expect(duel.containsKey('champion_user_id'), isFalse);
    expect(profiles.asked.single, [const UserId(kOwnerUserId)]);
  });
}
