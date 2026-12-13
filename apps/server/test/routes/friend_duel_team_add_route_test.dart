import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/teams/[teamId]/members/index.dart'
    as members_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _teamId = '51515151-5151-5151-5151-515151515151';
const _otherTeamId = '52525252-5252-5252-5252-525252525252';

/// A player of the group whom the leader adds.
const _player = kParticipantId;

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

/// A seat written by the store: who, in which team.
typedef _Seat = ({FriendDuelTeamId team, UserId user});

/// The teams of the room and the one write this route reaches.
final class _Teams implements FriendDuelTeamStore {
  final List<FriendDuelTeam> teams = <FriendDuelTeam>[];
  final List<_Seat> seated = <_Seat>[];
  AppError? refusal;

  /// The room the store answers after the seat; the room as read when null.
  FriendDuel? after;

  FriendDuel? read;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(List<FriendDuelTeam>.of(teams));

  @override
  Future<Result<FriendDuel>> addTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  }) async {
    final AppError? error = refusal;
    if (error != null) return Result.err(error);
    seated.add((team: teamId, user: userId));
    return Result.ok(after ?? read!);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Owners implements OwnerNotices {
  _Owners({this.fails = false});

  final bool fails;
  final List<String> told = <String>[];

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async {
    told.add(title);
    if (fails) {
      return const Result.err(
        AppError.transient('owner.inbox_down', 'the inbox is down'),
      );
    }
    return const Result.ok(null);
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

FriendDuelTeam _team(String id, String leader) => FriendDuelTeam.fromStored(
  id: FriendDuelTeamId(id),
  duelId: const FriendDuelId(_duelId),
  leaderId: UserId(leader),
  name: 'Falcons',
  slot: null,
  createdAt: DateTime.utc(2026, 12, 11),
);

// NKtmd09c3
/// POST `/groups/{id}/duels/{duelId}/teams/{teamId}/members` through the real
/// use-case. The room's organizer is the owner of the group; the member
/// leads the team and adds `_player`, another member of the group. The route
/// answers `{"added": true}`, not the room's page.
void main() {
  late _Rooms rooms;
  late _Teams teams;
  late _Owners owners;
  late InMemoryGroupRepository groups;

  setUp(() {
    rooms = _Rooms()..room = _room();
    teams = _Teams()
      ..read = rooms.room
      ..teams.add(_team(_teamId, kMemberUserId));
    owners = _Owners();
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
        addFriendDuelTeamMember: AddFriendDuelTeamMember(
          groups: groups,
          rooms: rooms,
          teams: teams,
          clock: FixedClock(DateTime.utc(2026, 12, 13)),
          owners: owners,
        ),
        ownerSwitches: switches,
      );

  Future<Response> post(
    Object? body, {
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    String teamId = _teamId,
    HttpMethod method = HttpMethod.post,
  }) => members_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      body: body,
      method: method,
    ),
    groupId,
    _duelId,
    teamId,
  );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  test('the leader adds a member and the route answers added', () async {
    final response = await post({'user_id': _player});

    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'added': true});
    expect(teams.seated, hasLength(1));
    expect(teams.seated.single.team.value, _teamId);
    expect(teams.seated.single.user, const UserId(_player));
    expect(owners.told, isEmpty);
  });

  test('the seat that fills the room tells the owners', () async {
    teams.after = _room(status: FriendDuelStatus.awaitingApproval);

    final response = await post({'user_id': _player});

    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'added': true});
    expect(owners.told, hasLength(1));
  });

  test('a notice that fails never fails the addition', () async {
    owners = _Owners(fails: true);
    teams.after = _room(status: FriendDuelStatus.awaitingApproval);

    final response = await post({'user_id': _player});

    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'added': true});
    expect(owners.told, hasLength(1));
    expect(teams.seated, hasLength(1));
  });

  test('only the leader of the team adds to it', () async {
    final response = await post({
      'user_id': _player,
    }, principal: ownerPrincipal());

    expect(response.statusCode, HttpStatus.unauthorized);
    expect(await codeOf(response), 'friend_duel.not_team_leader');
    expect(teams.seated, isEmpty);
  });

  test('another leader cannot take the organizer', () async {
    final response = await post({'user_id': kOwnerUserId});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.organizer_leads_own_team');
    expect(teams.seated, isEmpty);
  });

  test('the organizer who leads a team may add themselves', () async {
    teams.teams
      ..clear()
      ..add(_team(_teamId, kOwnerUserId));

    final response = await post({
      'user_id': kOwnerUserId,
    }, principal: ownerPrincipal());

    expect(response.statusCode, HttpStatus.ok);
    expect(teams.seated.single.user, const UserId(kOwnerUserId));
  });

  test('a player outside the group is refused', () async {
    final response = await post({'user_id': kNonMemberUserId});

    expect(response.statusCode, HttpStatus.unauthorized);
    expect(await codeOf(response), 'friend_duel.not_group_member');
    expect(teams.seated, isEmpty);
  });

  test('a team that is not in the room is not found', () async {
    final response = await post({'user_id': _player}, teamId: _otherTeamId);

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.team_not_found');
    expect(teams.seated, isEmpty);
  });

  test('the store refusing a full team passes through', () async {
    teams.refusal = const AppError.invariant(
      'friend_duel.team_full',
      'the team is full',
    );

    final response = await post({'user_id': _player});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.team_full');
  });

  test('a malformed team id or user id adds nobody', () async {
    final team = await post({'user_id': _player}, teamId: 'x');
    final user = await post({'user_id': 'x'});

    expect(team.statusCode, HttpStatus.badRequest);
    expect(await codeOf(team), 'gamification.friend_duel_team_id_malformed');
    expect(user.statusCode, HttpStatus.badRequest);
    expect(await codeOf(user), 'identity.user_id_malformed');
    expect(teams.seated, isEmpty);
  });

  test('a missing or non-string user id is a bad request', () async {
    final missing = await post(<String, Object?>{});
    final number = await post({'user_id': 7});

    for (final response in [missing, number]) {
      expect(response.statusCode, HttpStatus.badRequest);
      expect(await codeOf(response), 'request.field_missing');
    }
    expect(teams.seated, isEmpty);
  });

  test('a body that is not an object is a bad request', () async {
    final response = await post(<Object?>[_player]);

    expect(response.statusCode, HttpStatus.badRequest);
    expect(await codeOf(response), 'request.body_not_object');
    expect(teams.seated, isEmpty);
  });

  test('an individual room has no teams', () async {
    rooms.room = _room(mode: FriendDuelMode.individual);

    final response = await post({'user_id': _player});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.not_team_room');
    expect(teams.seated, isEmpty);
  });

  test('a room that no longer gathers takes no player', () async {
    rooms.room = _room(status: FriendDuelStatus.awaitingApproval);

    final response = await post({'user_id': _player});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.not_gathering');
    expect(teams.seated, isEmpty);
  });

  test('a suspended room does not change', () async {
    rooms.room = _room(suspendedAt: DateTime.utc(2026, 12, 12));

    final response = await post({'user_id': _player});

    expect(await codeOf(response), 'friend_duel.suspended');
    expect(teams.seated, isEmpty);
  });

  test('a missing room is not found', () async {
    rooms.room = null;

    final response = await post({'user_id': _player});

    expect(await codeOf(response), 'friend_duel.not_found');
    expect(teams.seated, isEmpty);
  });

  test('someone outside the group does not see the room', () async {
    final response = await post({
      'user_id': _player,
    }, principal: nonMemberPrincipal());

    expect(await codeOf(response), 'friend_duel.not_found');
    expect(teams.seated, isEmpty);
  });

  test('a malformed group id adds nobody', () async {
    final response = await post({'user_id': _player}, groupId: 'x');

    expect(await codeOf(response), 'group.group_id_malformed');
    expect(teams.seated, isEmpty);
  });

  test('the switch off refuses it', () async {
    final response = await post({
      'user_id': _player,
    }, switches: const _Closed());

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duels.paused');
    expect(teams.seated, isEmpty);
  });

  test('a root without the team use-case answers 503', () async {
    final response = await members_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(),
        principal: memberPrincipal(),
        body: {'user_id': _player},
      ),
      kGroupId,
      _duelId,
      _teamId,
    );

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect(await codeOf(response), 'friend_duels.unavailable');
  });

  test('only POST is served', () async {
    final response = await post(null, method: HttpMethod.get);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
    expect(teams.seated, isEmpty);
  });
}
