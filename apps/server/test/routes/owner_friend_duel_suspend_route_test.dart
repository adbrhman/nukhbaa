import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/owner/friend-duels/[duelId]/suspend.dart' as suspend_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _otherAdmin = '0c0c0c0c-0c0c-4c0c-8c0c-0c0c0c0c0c0c';

/// Only the read and the one write this route reaches.
final class _Store implements FriendDuelStore {
  FriendDuel? room;
  final List<UserId> suspensions = <UserId>[];

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<FriendDuel>> suspend({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) async {
    suspensions.add(by);
    return Result.ok(room!);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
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

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

FriendDuel _room({
  FriendDuelStatus status = FriendDuelStatus.running,
  DateTime? suspendedAt,
  DateTime? deletedAt,
}) => FriendDuel.fromStored(
  id: (FriendDuelId.tryParse(_duelId) as Ok<FriendDuelId>).value,
  groupId: const GroupId(kGroupId),
  creatorId: const UserId('bbbbbbbb-0000-0000-0000-000000000001'),
  name: 'Room',
  size: 10,
  status: status,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: suspendedAt,
  deletedAt: deletedAt,
  createdAt: DateTime.utc(2026, 12, 10),
);

// NKfdl21a
/// POST `/owner/friend-duels/{duelId}/suspend` through the real use-case. The
/// owner seat is the harness admin; the owner gate itself is `/owner`'s
/// middleware and is tested with it.
void main() {
  late _Store store;

  setUp(() {
    store = _Store()..room = _room();
  });

  CompositionRoot rootWith({bool wired = true, OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        moderateFriendDuel: wired
            ? ModerateFriendDuel(
                store: store,
                owners: const _Seats(),
                clock: FixedClock(DateTime.utc(2026, 12, 12)),
              )
            : null,
        ownerSwitches: switches,
      );

  Future<Response> call({
    AuthenticatedUser? principal,
    bool wired = true,
    OwnerSwitches? switches,
    String duelId = _duelId,
    HttpMethod method = HttpMethod.post,
  }) => suspend_route.onRequest(
    wireContext(
      root: rootWith(wired: wired, switches: switches),
      principal: principal ?? adminPrincipal(),
      method: method,
    ),
    duelId,
  );

  Future<void> expectRefused(String code) async {
    final response = await call();

    expect(response.statusCode, HttpStatus.conflict);
    expect((await decodeBody(response))['code'], code);
    expect(store.suspensions, isEmpty);
  }

  test('the owner suspends a running room and is recorded', () async {
    final response = await call();

    expect(response.statusCode, HttpStatus.ok);
    expect(await decodeBody(response), {'suspended': true});
    expect(store.suspensions, [const UserId(kAdminId)]);
  });

  test('a room still waiting for the owner can be suspended', () async {
    store.room = _room(status: FriendDuelStatus.awaitingApproval);

    final response = await call();

    expect(response.statusCode, HttpStatus.ok);
    expect(store.suspensions, hasLength(1));
  });

  test('the owner suspends while the players are paused', () async {
    final response = await call(switches: const _Closed());

    expect(response.statusCode, HttpStatus.ok);
    expect(store.suspensions, hasLength(1));
  });

  test('a suspended room is refused', () async {
    store.room = _room(suspendedAt: DateTime.utc(2026, 12, 11));

    await expectRefused('friend_duel.already_suspended');
  });

  test('a finished, cancelled or rejected room is refused', () async {
    for (final status in <FriendDuelStatus>[
      FriendDuelStatus.finished,
      FriendDuelStatus.cancelled,
      FriendDuelStatus.rejected,
    ]) {
      store.room = _room(status: status);

      await expectRefused('friend_duel.not_open');
    }
  });

  test('a deleted room is refused', () async {
    store.room = _room(deletedAt: DateTime.utc(2026, 12, 11));

    await expectRefused('friend_duel.deleted');
  });

  test('a missing room is not found', () async {
    store.room = null;

    await expectRefused('friend_duel.not_found');
  });

  test('an admin who is not the owner is refused', () async {
    final response = await call(
      principal: const AuthenticatedUser(
        userId: UserId(_otherAdmin),
        role: PlatformRole.admin,
      ),
    );

    expect(response.statusCode, HttpStatus.conflict);
    expect((await decodeBody(response))['code'], 'admin.owner_only');
    expect(store.suspensions, isEmpty);
  });

  test('a player is refused', () async {
    final response = await call(principal: userPrincipal());

    expect(response.statusCode, isNot(HttpStatus.ok));
    expect(store.suspensions, isEmpty);
  });

  test('a malformed room id is refused', () async {
    final response = await call(duelId: 'nope');

    expect(response.statusCode, isNot(HttpStatus.ok));
    expect(store.suspensions, isEmpty);
  });

  test('an unwired root answers 503 and any other method 405', () async {
    final unwired = await call(wired: false);
    expect(unwired.statusCode, HttpStatus.serviceUnavailable);
    expect((await decodeBody(unwired))['code'], 'friend_duels.unavailable');

    final get = await call(method: HttpMethod.get);
    expect(get.statusCode, HttpStatus.methodNotAllowed);
  });
}
