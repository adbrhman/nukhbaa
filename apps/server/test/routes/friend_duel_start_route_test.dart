import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/start.dart' as start_route;
import 'competition_route_harness.dart';

// NKtlg10e4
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

/// Only the reads this route reaches.
final class _Store implements FriendDuelStore {
  FriendDuel room = _room();

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// Team one has six players, team two has [second].
final class _Teams implements FriendDuelTeamStore {
  int second = 6;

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
    _two: [for (var i = 7; i < 7 + second; i++) _player(i)],
  });

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// Team one's players have 10 points each, team two's have [second].
final class _Strengths implements FriendDuelStrengthReader {
  int second = 10;

  @override
  Future<Result<Map<UserId, int>>> currentPointsOf({
    required List<UserId> players,
    required DateTime at,
  }) async {
    final first = {for (var i = 1; i <= 6; i++) _player(i)};
    return Result.ok({
      for (final player in players)
        player: first.contains(player) ? 10 : second,
    });
  }
}

final class _Starter implements FriendDuelStartStore {
  _Starter(this.store);

  final _Store store;
  final List<UserId> starts = [];

  @override
  Future<Result<FriendDuel>> startTeamRoom({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) async {
    starts.add(by);
    return store.room.markFull();
  }
}

final class _Owners implements OwnerNotices {
  int told = 0;

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async {
    told++;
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

/// `POST .../start` through the real use-case.
void main() {
  late _Store store;
  late _Teams teams;
  late _Strengths strengths;
  late _Starter starter;
  late _Owners owners;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store();
    teams = _Teams();
    strengths = _Strengths();
    starter = _Starter(store);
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
      );
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        startFriendDuelTeamRoom: StartFriendDuelTeamRoom(
          rooms: store,
          groups: groups,
          teams: teams,
          strengths: strengths,
          starter: starter,
          clock: FixedClock(DateTime.utc(2026, 12, 14)),
          owners: owners,
        ),
        ownerSwitches: switches,
      );

  Future<Response> start({
    Object body = const <String, Object?>{},
    AuthenticatedUser? principal,
    CompositionRoot? root,
    HttpMethod method = HttpMethod.post,
  }) => start_route.onRequest(
    wireContext(
      root: root ?? rootWith(),
      principal: principal ?? ownerPrincipal(),
      method: method,
      body: body,
    ),
    kGroupId,
    _duelId,
  );

  Future<void> expectStarted(Response response) async {
    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'started': true});
    expect(starter.starts, const [UserId(kOwnerUserId)]);
    expect(owners.told, 1);
  }

  Future<void> expectRefused(Response response, int status, String code) async {
    expect(response.statusCode, status);
    expect((await decodeBody(response))['code'], code);
    expect(starter.starts, isEmpty);
    expect(owners.told, 0);
  }

  test('the organizer starts a balanced full room', () async {
    await expectStarted(await start());
  });

  test('unbalanced teams start only when confirmed', () async {
    strengths.second = 5;

    await expectRefused(
      await start(),
      HttpStatus.conflict,
      'friend_duel.unbalanced_not_confirmed',
    );
    await expectStarted(await start(body: {'confirmed': true}));
  });

  test('confirmed that is not a boolean is refused', () async {
    await expectRefused(
      await start(body: {'confirmed': 'yes'}),
      HttpStatus.badRequest,
      'request.field_type',
    );
  });

  test('a team short of a player does not start', () async {
    teams.second = 5;

    await expectRefused(
      await start(),
      HttpStatus.conflict,
      'friend_duel.not_full',
    );
  });

  test('only the organizer starts', () async {
    await expectRefused(
      await start(principal: memberPrincipal()),
      HttpStatus.unauthorized,
      'friend_duel.not_organizer',
    );
  });

  test('a started room is not started again', () async {
    store.room = _room(status: FriendDuelStatus.awaitingApproval);

    await expectRefused(
      await start(),
      HttpStatus.conflict,
      'friend_duel.not_gathering',
    );
  });

  test('the switch off refuses the start', () async {
    await expectRefused(
      await start(root: rootWith(switches: const _Closed())),
      HttpStatus.conflict,
      'friend_duels.paused',
    );
  });

  test('a root without the rooms answers 503', () async {
    final response = await start(root: CompositionRoot.forTesting());

    expect(response.statusCode, HttpStatus.serviceUnavailable);
  });

  test('start serves POST only', () async {
    final response = await start(method: HttpMethod.get);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
    expect(starter.starts, isEmpty);
  });
}
