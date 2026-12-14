import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/ties.dart' as ties_route;
import 'competition_route_harness.dart';

// NKtlg07b
const _duelId = '12121212-1212-1212-1212-121212121212';
const _otherGroupId = '77777777-7777-7777-7777-777777777777';
const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');

const _tie = FriendDuelTie(
  id: FriendDuelTieId('dddddddd-0000-4000-8000-000000000001'),
  stage: 1,
  place: 0,
  firstTeamId: _one,
  secondTeamId: _two,
  winnerTeamId: _two,
  decidedBy: FriendDuelTieDecidedBy.aggregate,
  legs: [
    FriendDuelTieLeg(
      legNo: 1,
      roundNo: 1,
      hostTeamId: _one,
      firstPoints: 8,
      secondPoints: 9,
    ),
    FriendDuelTieLeg(
      legNo: 2,
      roundNo: 2,
      hostTeamId: _two,
      firstPoints: 4,
      secondPoints: 7,
    ),
  ],
);

/// Only the reads this route reaches.
final class _Store implements FriendDuelStore {
  FriendDuel? room;

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      const Result.ok(<UserId>[]);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Ties implements FriendDuelTieStore {
  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async =>
      const Result.ok([_tie]);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

FriendDuel _room({FriendDuelStatus status = FriendDuelStatus.running}) =>
    FriendDuel.fromStored(
      id: (FriendDuelId.tryParse(_duelId) as Ok<FriendDuelId>).value,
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

/// GET `/groups/{id}/duels/{duelId}/ties` through the real use-case.
void main() {
  late _Store store;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store()..room = _room();
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        getFriendDuelTies: GetFriendDuelTies(
          store: store,
          groups: groups,
          ties: _Ties(),
        ),
        ownerSwitches: switches,
      );

  Future<Response> read({
    AuthenticatedUser? principal,
    CompositionRoot? root,
    String groupId = kGroupId,
    HttpMethod method = HttpMethod.get,
  }) => ties_route.onRequest(
    wireContext(
      root: root ?? rootWith(),
      principal: principal ?? memberPrincipal(),
      method: method,
    ),
    groupId,
    _duelId,
  );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  test('a member reads the ties with the totals and the legs', () async {
    final response = await read();

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    expect(body['stage_count'], 1);
    final tie = (body['ties']! as List<Object?>).single! as Map;
    expect(tie['first_total'], 12);
    expect(tie['second_total'], 16);
    expect(tie['winner_team_id'], _two.value);
    expect(tie['decided_by'], 'aggregate');
    expect(tie['legs'], hasLength(2));
  });

  test('a room not approved yet has no tie', () async {
    store.room = _room(status: FriendDuelStatus.gathering);

    final body = await decodeBody(await read());

    expect(body['ties'], isEmpty);
  });

  test('someone outside the group is told it is not found', () async {
    final response = await read(principal: nonMemberPrincipal());

    expect(await codeOf(response), 'friend_duel.not_found');
  });

  test('the room of another group in the path is not found', () async {
    final response = await read(groupId: _otherGroupId);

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
