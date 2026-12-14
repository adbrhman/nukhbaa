import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/distribute.dart'
    as distribute_route;
// The same reason as above.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/teams/[teamId]/members/[userId]/index.dart'
    as member_route;
import 'competition_route_harness.dart';

// NKtlg10e3
const _duelId = '12121212-1212-1212-1212-121212121212';
const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');

UserId _player(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

/// A room of two teams of six, organized by the group's owner.
FriendDuel _room({FriendDuelStatus status = FriendDuelStatus.gathering}) =>
    FriendDuel.fromStored(
      id: const FriendDuelId(_duelId),
      groupId: const GroupId(kGroupId),
      creatorId: const UserId(kOwnerUserId),
      name: 'Cup',
      size: 12,
      status: status,
      approvedBy: null,
      approvedAt: null,
      suspendedAt: null,
      deletedAt: null,
      createdAt: DateTime.utc(2026, 12, 10),
      mode: FriendDuelMode.teams,
      teamSize: 6,
    );

/// Only the reads these routes reach.
final class _Store implements FriendDuelStore {
  FriendDuel room = _room();

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// Team one has six players, team two has five.
final class _Teams implements FriendDuelTeamStore {
  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok([
        for (final (id, leader) in [(_one, _player(1)), (_two, _player(7))])
          FriendDuelTeam.fromStored(
            id: id,
            duelId: duelId,
            leaderId: leader,
            name: 'Team',
            slot: null,
            createdAt: DateTime.utc(2026, 12, 11),
          ),
      ]);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok({
    _one: [for (var i = 1; i <= 6; i++) _player(i)],
    _two: [for (var i = 7; i <= 11; i++) _player(i)],
  });

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Roster implements FriendDuelRosterStore {
  _Roster(this.store);

  final _Store store;
  final List<Map<UserId, FriendDuelTeamId>> writes = [];

  @override
  Future<Result<FriendDuel>> placePlayers({
    required FriendDuelId duelId,
    required Map<UserId, FriendDuelTeamId> placements,
    required DateTime at,
  }) async {
    writes.add(placements);
    return Result.ok(store.room);
  }
}

/// Team one's players have 10 points each, team two's have 5.
final class _Strengths implements FriendDuelStrengthReader {
  @override
  Future<Result<Map<UserId, int>>> currentPointsOf({
    required List<UserId> players,
    required DateTime at,
  }) async {
    final first = {for (var i = 1; i <= 6; i++) _player(i)};
    return Result.ok({
      for (final player in players) player: first.contains(player) ? 10 : 5,
    });
  }
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

/// `PUT .../members/{userId}` and `POST .../distribute` through the real
/// use-cases.
void main() {
  late _Store store;
  late _Roster roster;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store();
    roster = _Roster(store);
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

  CompositionRoot rootWith({OwnerSwitches? switches}) {
    final clock = FixedClock(DateTime.utc(2026, 12, 14));
    return CompositionRoot.forTesting(
      moveFriendDuelTeamPlayer: MoveFriendDuelTeamPlayer(
        rooms: store,
        groups: groups,
        teams: _Teams(),
        roster: roster,
        clock: clock,
      ),
      distributeFriendDuelTeams: DistributeFriendDuelTeams(
        rooms: store,
        groups: groups,
        teams: _Teams(),
        roster: roster,
        strengths: _Strengths(),
        clock: clock,
      ),
      ownerSwitches: switches,
    );
  }

  Future<Response> move({
    Object body = const <String, Object?>{},
    AuthenticatedUser? principal,
    CompositionRoot? root,
  }) => member_route.onRequest(
    wireContext(
      root: root ?? rootWith(),
      principal: principal ?? ownerPrincipal(),
      method: HttpMethod.put,
      body: body,
    ),
    kGroupId,
    _duelId,
    _two.value,
    _player(2).value,
  );

  Future<Response> distribute({
    AuthenticatedUser? principal,
    CompositionRoot? root,
    HttpMethod method = HttpMethod.post,
  }) => distribute_route.onRequest(
    wireContext(
      root: root ?? rootWith(),
      principal: principal ?? ownerPrincipal(),
      method: method,
    ),
    kGroupId,
    _duelId,
  );

  Future<void> expectRefused(Response response, int status, String code) async {
    expect(response.statusCode, status);
    expect((await decodeBody(response))['code'], code);
    expect(roster.writes, isEmpty);
  }

  test('the organizer moves a player into a free place', () async {
    final response = await move();

    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'moved': true});
    expect(roster.writes, [
      {_player(2): _two},
    ]);
  });

  test('swap_with sends a player back the other way', () async {
    final response = await move(body: {'swap_with': _player(8).value});

    expect(response.statusCode, HttpStatus.ok);
    expect(roster.writes, [
      {_player(2): _two, _player(8): _one},
    ]);
  });

  test('swap_with that is not a string is refused', () async {
    await expectRefused(
      await move(body: {'swap_with': 8}),
      HttpStatus.badRequest,
      'request.field_type',
    );
  });

  test('the organizer has the players distributed', () async {
    final response = await distribute();

    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'distributed': true});
    expect(roster.writes, hasLength(1));
  });

  test('only the organizer changes the teams', () async {
    await expectRefused(
      await move(principal: memberPrincipal()),
      HttpStatus.unauthorized,
      'friend_duel.not_organizer',
    );
    await expectRefused(
      await distribute(principal: memberPrincipal()),
      HttpStatus.unauthorized,
      'friend_duel.not_organizer',
    );
  });

  test('a started room is locked', () async {
    store.room = _room(status: FriendDuelStatus.awaitingApproval);

    await expectRefused(
      await move(),
      HttpStatus.conflict,
      'friend_duel.teams_locked',
    );
    await expectRefused(
      await distribute(),
      HttpStatus.conflict,
      'friend_duel.teams_locked',
    );
  });

  test('the switch off refuses both', () async {
    final root = rootWith(switches: const _Closed());

    await expectRefused(
      await move(root: root),
      HttpStatus.conflict,
      'friend_duels.paused',
    );
    await expectRefused(
      await distribute(root: root),
      HttpStatus.conflict,
      'friend_duels.paused',
    );
  });

  test('a root without the rooms answers 503', () async {
    final root = CompositionRoot.forTesting();

    expect((await move(root: root)).statusCode, HttpStatus.serviceUnavailable);
    expect(
      (await distribute(root: root)).statusCode,
      HttpStatus.serviceUnavailable,
    );
  });

  test('distribute serves POST only', () async {
    final response = await distribute(method: HttpMethod.get);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
    expect(roster.writes, isEmpty);
  });
}
