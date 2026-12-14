import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/balance.dart' as balance_route;
import 'competition_route_harness.dart';

// NKtlg10e1
const _duelId = '12121212-1212-1212-1212-121212121212';
const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');

UserId _player(int i) =>
    UserId('a0000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

/// Only the reads this route reaches.
final class _Store implements FriendDuelStore {
  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async => Result.ok(
    FriendDuel.fromStored(
      id: id,
      groupId: const GroupId(kGroupId),
      creatorId: const UserId(kOwnerUserId),
      name: 'Cup',
      size: 12,
      status: FriendDuelStatus.gathering,
      approvedBy: null,
      approvedAt: null,
      suspendedAt: null,
      deletedAt: null,
      createdAt: DateTime.utc(2026, 12, 10),
      mode: FriendDuelMode.teams,
      teamSize: 6,
    ),
  );

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      const Result.ok(<UserId>[]);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// Two teams of six; team two may be left empty.
final class _Teams implements FriendDuelTeamStore {
  bool secondManned = true;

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
    if (secondManned) _two: [for (var i = 7; i <= 12; i++) _player(i)],
  });

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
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

final class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 14, 9);
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

/// GET `/groups/{id}/duels/{duelId}/balance` through the real use-case.
void main() {
  late _Teams teams;
  late InMemoryGroupRepository groups;

  setUp(() {
    teams = _Teams();
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        getFriendDuelBalance: GetFriendDuelBalance(
          store: _Store(),
          groups: groups,
          teams: teams,
          strengths: _Strengths(),
          clock: _Clock(),
        ),
        ownerSwitches: switches,
      );

  Future<Response> read({
    AuthenticatedUser? principal,
    CompositionRoot? root,
    HttpMethod method = HttpMethod.get,
  }) => balance_route.onRequest(
    wireContext(
      root: root ?? rootWith(),
      principal: principal ?? memberPrincipal(),
      method: method,
    ),
    kGroupId,
    _duelId,
  );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  test('a member reads the balance of the teams', () async {
    final response = await read();

    expect(response.statusCode, HttpStatus.ok);
    final balance = (await decodeBody(response))['balance']! as Map;
    expect(balance['percent'], 50);
    expect(balance['unbalanced'], isTrue);
    expect(balance['weakest_team_id'], _two.value);
    expect(balance['strongest_team_id'], _one.value);
  });

  test('one manned team leaves nothing to compare', () async {
    teams.secondManned = false;

    final body = await decodeBody(await read());

    expect(body.containsKey('balance'), isTrue);
    expect(body['balance'], isNull);
  });

  test('someone outside the group is told it is not found', () async {
    final response = await read(principal: nonMemberPrincipal());

    expect(await codeOf(response), 'friend_duel.not_found');
  });

  test('the switch off refuses the read', () async {
    final response = await read(root: rootWith(switches: const _Closed()));

    expect(await codeOf(response), 'friend_duels.paused');
  });

  test('a root without the rooms answers 503', () async {
    final response = await read(root: CompositionRoot.forTesting());

    expect(response.statusCode, HttpStatus.serviceUnavailable);
  });

  test('only GET is served', () async {
    final response = await read(method: HttpMethod.post);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}
