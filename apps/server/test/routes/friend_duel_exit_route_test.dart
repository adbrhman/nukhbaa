import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/cancel.dart' as cancel_route;
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/leave.dart' as leave_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';

/// Only the read and the two writes these routes reach.
final class _Store implements FriendDuelStore {
  FriendDuel? room;
  final List<UserId> removed = <UserId>[];
  final List<UserId> cancelledBy = <UserId>[];
  AppError? refusal;

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<FriendDuel>> removePlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) async {
    final AppError? error = refusal;
    if (error != null) return Result.err(error);
    removed.add(userId);
    return Result.ok(room!);
  }

  @override
  Future<Result<FriendDuel>> cancel({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) async {
    final AppError? error = refusal;
    if (error != null) return Result.err(error);
    cancelledBy.add(userId);
    return Result.ok(room!);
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

FriendDuel _room({
  FriendDuelStatus status = FriendDuelStatus.gathering,
  DateTime? suspendedAt,
}) => FriendDuel.fromStored(
  id: (FriendDuelId.tryParse(_duelId) as Ok<FriendDuelId>).value,
  groupId: const GroupId(kGroupId),
  creatorId: const UserId(kOwnerUserId),
  name: 'Room',
  size: 10,
  status: status,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: suspendedAt,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 10),
);

// NKfdl19
/// POST `/groups/{id}/duels/{duelId}/leave` and `.../cancel` through the real
/// use-cases. The room's creator is the owner principal; the member is a
/// plain member of the group.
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
        leaveFriendDuel: LeaveFriendDuel(
          store: store,
          clock: FixedClock(DateTime.utc(2026, 12, 12)),
        ),
        cancelFriendDuel: CancelFriendDuel(
          groups: groups,
          store: store,
          clock: FixedClock(DateTime.utc(2026, 12, 12)),
        ),
        ownerSwitches: switches,
      );

  Future<Response> leave({
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    HttpMethod method = HttpMethod.post,
  }) => leave_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      method: method,
    ),
    groupId,
    _duelId,
  );

  Future<Response> cancel({
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    HttpMethod method = HttpMethod.post,
  }) => cancel_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? ownerPrincipal(),
      method: method,
    ),
    groupId,
    _duelId,
  );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  group('POST leave', () {
    test('a player gives up the seat', () async {
      final response = await leave();

      expect(response.statusCode, HttpStatus.ok);
      expect(await decodeBody(response), {'left': true});
      expect(store.removed, [const UserId(kMemberUserId)]);
    });

    test('the creator cannot leave their own room', () async {
      final response = await leave(principal: ownerPrincipal());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.creator_cannot_leave');
      expect(store.removed, isEmpty);
    });

    test('a missing room is not found', () async {
      store.room = null;

      final response = await leave();

      expect(await codeOf(response), 'friend_duel.not_found');
      expect(store.removed, isEmpty);
    });

    test('a suspended room does not change', () async {
      store.room = _room(suspendedAt: DateTime.utc(2026, 12, 11));

      final response = await leave();

      expect(await codeOf(response), 'friend_duel.suspended');
      expect(store.removed, isEmpty);
    });

    test('an approved room keeps its seats', () async {
      store.room = _room(status: FriendDuelStatus.running);

      final response = await leave();

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_leavable');
      expect(store.removed, isEmpty);
    });

    test('someone who holds no seat is refused by the store', () async {
      store.refusal = const AppError.authorization(
        'friend_duel.not_member',
        'not a player',
      );

      final response = await leave();

      expect(response.statusCode, HttpStatus.unauthorized);
      expect(await codeOf(response), 'friend_duel.not_member');
    });

    test('a malformed group id removes nobody', () async {
      final response = await leave(groupId: 'x');

      expect(await codeOf(response), 'group.group_id_malformed');
      expect(store.removed, isEmpty);
    });

    test('the switch off refuses it', () async {
      final response = await leave(switches: const _Closed());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duels.paused');
      expect(store.removed, isEmpty);
    });

    test('a root without the rooms answers 503', () async {
      final response = await leave_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: memberPrincipal(),
        ),
        kGroupId,
        _duelId,
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect(await codeOf(response), 'friend_duels.unavailable');
    });

    test('only POST is served', () async {
      final response = await leave(method: HttpMethod.get);

      expect(response.statusCode, HttpStatus.methodNotAllowed);
      expect(store.removed, isEmpty);
    });
  });

  group('POST cancel', () {
    test('the creator cancels the room', () async {
      final response = await cancel();

      expect(response.statusCode, HttpStatus.ok);
      expect(await decodeBody(response), {'cancelled': true});
      expect(store.cancelledBy, [const UserId(kOwnerUserId)]);
    });

    test('a full room waiting for the owner can be cancelled', () async {
      store.room = _room(status: FriendDuelStatus.awaitingApproval);

      final response = await cancel();

      expect(response.statusCode, HttpStatus.ok);
      expect(store.cancelledBy, hasLength(1));
    });

    test('another member of the group is refused', () async {
      final response = await cancel(principal: memberPrincipal());

      expect(response.statusCode, HttpStatus.unauthorized);
      expect(await codeOf(response), 'friend_duel.not_creator');
      expect(store.cancelledBy, isEmpty);
    });

    test('someone outside the group is told it is not found', () async {
      final response = await cancel(principal: nonMemberPrincipal());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_found');
      expect(store.cancelledBy, isEmpty);
    });

    test('a missing room is not found', () async {
      store.room = null;

      final response = await cancel();

      expect(await codeOf(response), 'friend_duel.not_found');
    });

    test('a suspended room does not change', () async {
      store.room = _room(suspendedAt: DateTime.utc(2026, 12, 11));

      final response = await cancel();

      expect(await codeOf(response), 'friend_duel.suspended');
      expect(store.cancelledBy, isEmpty);
    });

    test('a room that began cannot be cancelled', () async {
      store.room = _room(status: FriendDuelStatus.running);

      final response = await cancel();

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_cancellable');
      expect(store.cancelledBy, isEmpty);
    });

    test('a malformed group id cancels nothing', () async {
      final response = await cancel(groupId: 'x');

      expect(await codeOf(response), 'group.group_id_malformed');
      expect(store.cancelledBy, isEmpty);
    });

    test('the switch off refuses it', () async {
      final response = await cancel(switches: const _Closed());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duels.paused');
      expect(store.cancelledBy, isEmpty);
    });

    test('a root without the rooms answers 503', () async {
      final response = await cancel_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: ownerPrincipal(),
        ),
        kGroupId,
        _duelId,
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect(await codeOf(response), 'friend_duels.unavailable');
    });

    test('only POST is served', () async {
      final response = await cancel(method: HttpMethod.get);

      expect(response.statusCode, HttpStatus.methodNotAllowed);
      expect(store.cancelledBy, isEmpty);
    });
  });
}
