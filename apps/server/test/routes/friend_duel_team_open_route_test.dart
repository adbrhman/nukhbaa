import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/teams/index.dart'
    as teams_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _newTeamId = '51515151-5151-5151-5151-515151515151';

/// The leaders of teams opened before the request.
const _leaderA = 'a1a1a1a1-a1a1-a1a1-a1a1-a1a1a1a1a1a1';
const _leaderB = 'a2a2a2a2-a2a2-a2a2-a2a2-a2a2a2a2a2a2';
const _leaderC = 'a3a3a3a3-a3a3-a3a3-a3a3-a3a3a3a3a3a3';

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

/// The teams of the room and the one write this route reaches.
final class _Teams implements FriendDuelTeamStore {
  final List<FriendDuelTeam> teams = <FriendDuelTeam>[];
  final List<FriendDuelTeam> opened = <FriendDuelTeam>[];
  AppError? refusal;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(List<FriendDuelTeam>.of(teams));

  @override
  Future<Result<void>> openTeam(FriendDuelTeam team) async {
    final AppError? error = refusal;
    if (error != null) return Result.err(error);
    opened.add(team);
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

FriendDuelTeam _team(String id, String leader, String name) =>
    FriendDuelTeam.fromStored(
      id: FriendDuelTeamId(id),
      duelId: const FriendDuelId(_duelId),
      leaderId: UserId(leader),
      name: name,
      slot: null,
      createdAt: DateTime.utc(2026, 12, 11),
    );

// NKtmd09c2
/// POST `/groups/{id}/duels/{duelId}/teams` through the real use-case. The
/// room's organizer is the owner of the group; the member is a plain member.
/// The route answers the team it stored, not the room's page.
void main() {
  late _Rooms rooms;
  late _Teams teams;
  late InMemoryGroupRepository groups;

  setUp(() {
    rooms = _Rooms()..room = _room();
    teams = _Teams();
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
      );
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        openFriendDuelTeam: OpenFriendDuelTeam(
          groups: groups,
          rooms: rooms,
          teams: teams,
          idGenerator: ScriptedIdGenerator([_newTeamId]),
          clock: FixedClock(DateTime.utc(2026, 12, 13)),
        ),
        ownerSwitches: switches,
      );

  Future<Response> post(
    Object? body, {
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    HttpMethod method = HttpMethod.post,
  }) => teams_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      body: body,
      method: method,
    ),
    groupId,
    _duelId,
  );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  test('a member opens a team and the route answers it', () async {
    final response = await post({'name': '  Falcons  '});

    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {
      'schema_version': 1,
      'id': _newTeamId,
      'name': 'Falcons',
      'leader_id': kMemberUserId,
    });
    final stored = teams.opened.single;
    expect(stored.id.value, _newTeamId);
    expect(stored.duelId.value, _duelId);
    expect(stored.leaderId, const UserId(kMemberUserId));
    expect(stored.name, 'Falcons');
  });

  test('the organizer opens their own team', () async {
    final response = await post({
      'name': 'Owners',
    }, principal: ownerPrincipal());

    expect(response.statusCode, HttpStatus.ok);
    expect((await decodeBody(response))['leader_id'], kOwnerUserId);
    expect(teams.opened, hasLength(1));
  });

  test('a team name that is empty opens nothing', () async {
    final response = await post({'name': '   '});

    expect(response.statusCode, HttpStatus.badRequest);
    expect(await codeOf(response), 'friend_duel.team_name_empty');
    expect(teams.opened, isEmpty);
  });

  test('a team name that is too long opens nothing', () async {
    final response = await post({'name': 'x' * 41});

    expect(response.statusCode, HttpStatus.badRequest);
    expect(await codeOf(response), 'friend_duel.team_name_too_long');
    expect(teams.opened, isEmpty);
  });

  test('a missing or non-string name is a bad request', () async {
    final missing = await post(<String, Object?>{});
    final number = await post({'name': 7});

    for (final response in [missing, number]) {
      expect(response.statusCode, HttpStatus.badRequest);
      expect(await codeOf(response), 'request.field_missing');
    }
    expect(teams.opened, isEmpty);
  });

  test('a body that is not an object is a bad request', () async {
    final response = await post(<Object?>['Falcons']);

    expect(response.statusCode, HttpStatus.badRequest);
    expect(await codeOf(response), 'request.body_not_object');
    expect(teams.opened, isEmpty);
  });

  test('a leader who already leads a team opens no second', () async {
    teams.teams.add(
      _team('52525252-5252-5252-5252-525252525252', kMemberUserId, 'First'),
    );

    final response = await post({'name': 'Second'});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.already_leads_team');
    expect(teams.opened, isEmpty);
  });

  test('a room whose teams are all opened takes no more', () async {
    teams.teams.addAll([
      _team('61616161-6161-6161-6161-616161616161', _leaderA, 'A'),
      _team('62626262-6262-6262-6262-626262626262', _leaderB, 'B'),
      _team('63636363-6363-6363-6363-636363636363', _leaderC, 'C'),
      _team('64646464-6464-6464-6464-646464646464', kOwnerUserId, 'D'),
    ]);

    final response = await post({'name': 'Late'});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.teams_full');
    expect(teams.opened, isEmpty);
  });

  test('the last team is kept for the organizer', () async {
    teams.teams.addAll([
      _team('61616161-6161-6161-6161-616161616161', _leaderA, 'A'),
      _team('62626262-6262-6262-6262-626262626262', _leaderB, 'B'),
      _team('63636363-6363-6363-6363-636363636363', _leaderC, 'C'),
    ]);

    final refused = await post({'name': 'Late'});
    final organizer = await post({
      'name': 'Owners',
    }, principal: ownerPrincipal());

    expect(refused.statusCode, HttpStatus.conflict);
    expect(await codeOf(refused), 'friend_duel.organizer_team_reserved');
    expect(organizer.statusCode, HttpStatus.ok);
    expect(teams.opened.single.leaderId, const UserId(kOwnerUserId));
  });

  test('the store refusing the name passes through', () async {
    teams.refusal = const AppError.invariant(
      'friend_duel.team_name_taken',
      'taken',
    );

    final response = await post({'name': 'Falcons'});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.team_name_taken');
  });

  test('an individual room has no teams', () async {
    rooms.room = _room(mode: FriendDuelMode.individual);

    final response = await post({'name': 'Falcons'});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.not_team_room');
    expect(teams.opened, isEmpty);
  });

  test('a room that no longer gathers opens no team', () async {
    rooms.room = _room(status: FriendDuelStatus.awaitingApproval);

    final response = await post({'name': 'Falcons'});

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duel.not_gathering');
    expect(teams.opened, isEmpty);
  });

  test('a suspended room does not change', () async {
    rooms.room = _room(suspendedAt: DateTime.utc(2026, 12, 12));

    final response = await post({'name': 'Falcons'});

    expect(await codeOf(response), 'friend_duel.suspended');
    expect(teams.opened, isEmpty);
  });

  test('a missing room is not found', () async {
    rooms.room = null;

    final response = await post({'name': 'Falcons'});

    expect(await codeOf(response), 'friend_duel.not_found');
    expect(teams.opened, isEmpty);
  });

  test('someone outside the group does not see the room', () async {
    final response = await post({
      'name': 'Falcons',
    }, principal: nonMemberPrincipal());

    expect(await codeOf(response), 'friend_duel.not_found');
    expect(teams.opened, isEmpty);
  });

  test('a malformed group id opens nothing', () async {
    final response = await post({'name': 'Falcons'}, groupId: 'x');

    expect(await codeOf(response), 'group.group_id_malformed');
    expect(teams.opened, isEmpty);
  });

  test('the switch off refuses it', () async {
    final response = await post({'name': 'Falcons'}, switches: const _Closed());

    expect(response.statusCode, HttpStatus.conflict);
    expect(await codeOf(response), 'friend_duels.paused');
    expect(teams.opened, isEmpty);
  });

  test('a root without the team use-case answers 503', () async {
    final response = await teams_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(),
        principal: memberPrincipal(),
        body: {'name': 'Falcons'},
      ),
      kGroupId,
      _duelId,
    );

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect(await codeOf(response), 'friend_duels.unavailable');
  });

  test('only POST is served', () async {
    final response = await post(null, method: HttpMethod.get);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
    expect(teams.opened, isEmpty);
  });
}
