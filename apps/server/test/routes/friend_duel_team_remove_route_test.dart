import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/teams/[teamId]/members/[userId]/index.dart'
    as member_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _teamId = '51515151-5151-5151-5151-515151515151';
const _otherTeamId = '52525252-5252-5252-5252-525252525252';

/// A player of the team who is a member of the group.
const _player = kParticipantId;

/// A player of the team who has left the group since being added.
const _departed = kParticipantId2;

const _playerPrincipal = AuthenticatedUser(
  userId: UserId(_player),
  role: PlatformRole.user,
);

const _departedPrincipal = AuthenticatedUser(
  userId: UserId(_departed),
  role: PlatformRole.user,
);

/// Only the read this route's use-case reaches.
final class _Rooms implements FriendDuelStore {
  FriendDuel? room;

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// A departure written by the store: who, from which team.
typedef _Departure = ({FriendDuelTeamId team, UserId user});

/// The teams of the room and the one write this route reaches.
final class _Teams implements FriendDuelTeamStore {
  final List<FriendDuelTeam> teams = <FriendDuelTeam>[];
  final List<_Departure> removed = <_Departure>[];
  AppError? refusal;
  FriendDuel? read;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(List<FriendDuelTeam>.of(teams));

  @override
  Future<Result<FriendDuel>> removeTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  }) async {
    final AppError? error = refusal;
    if (error != null) return Result.err(error);
    removed.add((team: teamId, user: userId));
    return Result.ok(read!);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

/// A team room of four teams of ten, organized by the group's owner.
FriendDuel _room({
  FriendDuelStatus status = FriendDuelStatus.gathering,
  FriendDuelMode mode = FriendDuelMode.teams,
  DateTime? suspendedAt,
}) => FriendDuel.fromStored(
  id: (FriendDuelId.tryParse(_duelId) as Ok<FriendDuelId>).value,
  groupId: const GroupId(kGroupId),
  creatorId: const UserId(kOwnerUserId),
  name: 'Cup',
  size: mode == FriendDuelMode.teams ? 40 : 10,
  status: status,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: suspendedAt,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 10),
  mode: mode,
  teamSize: mode == FriendDuelMode.teams ? 10 : null,
);

/// The team of the room, led by the group's member.
final FriendDuelTeam _falcons = FriendDuelTeam.fromStored(
  id: const FriendDuelTeamId(_teamId),
  duelId: const FriendDuelId(_duelId),
  leaderId: const UserId(kMemberUserId),
  name: 'Falcons',
  slot: null,
  createdAt: DateTime.utc(2026, 12, 11),
);

// NKtmd09c4
/// DELETE `.../teams/{teamId}/members/{userId}` through the real use-case. The
/// member leads the team; the owner of the group organizes the room.
void main() {
  late _Rooms rooms;
  late _Teams teams;
  late InMemoryGroupRepository groups;

  setUp(() {
    rooms = _Rooms()..room = _room();
    teams = _Teams()
      ..read = rooms.room
      ..teams.add(_falcons);
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(
          id: kOwnerMembershipId,
          userId: kOwnerUserId,
          role: GroupRole.owner,
        ),
      )
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      )
      ..seedMembership(storedMembership(id: kReactionId, userId: _player));
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        removeFriendDuelTeamMember: RemoveFriendDuelTeamMember(
          groups: groups,
          rooms: rooms,
          teams: teams,
          clock: FixedClock(DateTime.utc(2026, 12, 13)),
        ),
        ownerSwitches: switches,
      );

  Future<Response> remove({
    String userId = _player,
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    String teamId = _teamId,
    HttpMethod method = HttpMethod.delete,
  }) => member_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      method: method,
    ),
    groupId,
    _duelId,
    teamId,
    userId,
  );

  Future<void> expectRefused(Response response, int status, String code) async {
    expect(response.statusCode, status);
    expect((await decodeBody(response))['code'], code);
    expect(teams.removed, isEmpty);
  }

  Future<void> expectRemoved(Response response, String userId) async {
    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'removed': true});
    expect(teams.removed, hasLength(1));
    expect(teams.removed.single.team.value, _teamId);
    expect(teams.removed.single.user, UserId(userId));
  }

  test('the leader takes a player out of the team', () async {
    await expectRemoved(await remove(), _player);
  });

  test('a player takes themselves out', () async {
    await expectRemoved(await remove(principal: _playerPrincipal), _player);
  });

  test('a player who left the group still takes themselves out', () async {
    await expectRemoved(
      await remove(userId: _departed, principal: _departedPrincipal),
      _departed,
    );
  });

  test('a room waiting for the owner still lets a player out', () async {
    rooms.room = _room(status: FriendDuelStatus.awaitingApproval);

    await expectRemoved(await remove(), _player);
  });

  test('neither the leader nor the player is refused', () async {
    await expectRefused(
      await remove(principal: ownerPrincipal()),
      HttpStatus.unauthorized,
      'friend_duel.not_team_leader',
    );
  });

  test('someone outside the group does not see the room', () async {
    await expectRefused(
      await remove(principal: nonMemberPrincipal()),
      HttpStatus.conflict,
      'friend_duel.not_found',
    );
  });

  test('the leader stays in the team', () async {
    await expectRefused(
      await remove(userId: kMemberUserId),
      HttpStatus.conflict,
      'friend_duel.leader_cannot_leave',
    );
  });

  test('a team that is not in the room is not found', () async {
    await expectRefused(
      await remove(teamId: _otherTeamId),
      HttpStatus.conflict,
      'friend_duel.team_not_found',
    );
  });

  test('a running room lets nobody out', () async {
    rooms.room = _room(status: FriendDuelStatus.running);

    await expectRefused(
      await remove(),
      HttpStatus.conflict,
      'friend_duel.not_leavable',
    );
  });

  test('a suspended room does not change', () async {
    rooms.room = _room(suspendedAt: DateTime.utc(2026, 12, 12));

    await expectRefused(
      await remove(),
      HttpStatus.conflict,
      'friend_duel.suspended',
    );
  });

  test('an individual room has no teams', () async {
    rooms.room = _room(mode: FriendDuelMode.individual);

    await expectRefused(
      await remove(),
      HttpStatus.conflict,
      'friend_duel.not_team_room',
    );
  });

  test('a missing room is not found', () async {
    rooms.room = null;

    await expectRefused(
      await remove(),
      HttpStatus.conflict,
      'friend_duel.not_found',
    );
  });

  test('the store refusing a stranger to the team passes through', () async {
    teams.refusal = const AppError.authorization(
      'friend_duel.not_member',
      'The user is not a player of the team',
    );

    await expectRefused(
      await remove(),
      HttpStatus.unauthorized,
      'friend_duel.not_member',
    );
  });

  test('a malformed id removes nobody', () async {
    await expectRefused(
      await remove(teamId: 'x'),
      HttpStatus.badRequest,
      'gamification.friend_duel_team_id_malformed',
    );
    await expectRefused(
      await remove(userId: 'x'),
      HttpStatus.badRequest,
      'identity.user_id_malformed',
    );
    await expectRefused(
      await remove(groupId: 'x'),
      HttpStatus.badRequest,
      'group.group_id_malformed',
    );
  });

  test('the switch off refuses it', () async {
    await expectRefused(
      await remove(switches: const _Closed()),
      HttpStatus.conflict,
      'friend_duels.paused',
    );
  });

  test('a root without the team use-case answers 503', () async {
    final response = await member_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(),
        principal: memberPrincipal(),
        method: HttpMethod.delete,
      ),
      kGroupId,
      _duelId,
      _teamId,
      _player,
    );

    await expectRefused(
      response,
      HttpStatus.serviceUnavailable,
      'friend_duels.unavailable',
    );
  });

  test('only DELETE is served', () async {
    final response = await remove(method: HttpMethod.post);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
    expect(teams.removed, isEmpty);
  });
}
