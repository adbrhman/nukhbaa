import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/owner/friend-duels/[duelId]/delete.dart' as delete_route;
// ignore: always_use_package_imports
import '../../routes/owner/friend-duels/[duelId]/resume.dart' as resume_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _otherAdmin = '0c0c0c0c-0c0c-4c0c-8c0c-0c0c0c0c0c0c';

/// Only the read and the two writes these routes reach.
final class _Store implements FriendDuelStore {
  FriendDuel? room;
  final List<UserId> resumptions = <UserId>[];
  final List<UserId> deletions = <UserId>[];

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<FriendDuel>> resume({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) async {
    resumptions.add(by);
    return Result.ok(room!);
  }

  @override
  Future<Result<FriendDuel>> delete({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) async {
    deletions.add(by);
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

// NKfdl21b
/// POST `/owner/friend-duels/{duelId}/resume` and `.../delete` through the
/// real use-case. The owner seat is the harness admin; the owner gate itself
/// is `/owner`'s middleware and is tested with it.
void main() {
  late _Store store;

  setUp(() {
    store = _Store()..room = _room(suspendedAt: DateTime.utc(2026, 12, 11));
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

  Future<Response> call(
    Future<Response> Function(RequestContext, String) route, {
    AuthenticatedUser? principal,
    bool wired = true,
    OwnerSwitches? switches,
    String duelId = _duelId,
    HttpMethod method = HttpMethod.post,
  }) => route(
    wireContext(
      root: rootWith(wired: wired, switches: switches),
      principal: principal ?? adminPrincipal(),
      method: method,
    ),
    duelId,
  );

  const otherAdmin = AuthenticatedUser(
    userId: UserId(_otherAdmin),
    role: PlatformRole.admin,
  );

  group('resume', () {
    Future<void> expectRefused(String code) async {
      final response = await call(resume_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], code);
      expect(store.resumptions, isEmpty);
    }

    test('the owner resumes a suspended room and is recorded', () async {
      final response = await call(resume_route.onRequest);

      expect(response.statusCode, HttpStatus.ok);
      expect(await decodeBody(response), {'resumed': true});
      expect(store.resumptions, [const UserId(kAdminId)]);
      expect(store.deletions, isEmpty);
    });

    test('the owner resumes while the players are paused', () async {
      final response = await call(
        resume_route.onRequest,
        switches: const _Closed(),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(store.resumptions, hasLength(1));
    });

    test('a room that is not suspended is refused', () async {
      store.room = _room();

      await expectRefused('friend_duel.not_suspended');
    });

    test('a deleted room is refused', () async {
      store.room = _room(
        suspendedAt: DateTime.utc(2026, 12, 11),
        deletedAt: DateTime.utc(2026, 12, 11),
      );

      await expectRefused('friend_duel.deleted');
    });

    test('a missing room is not found', () async {
      store.room = null;

      await expectRefused('friend_duel.not_found');
    });

    test('an admin who is not the owner is refused', () async {
      final response = await call(
        resume_route.onRequest,
        principal: otherAdmin,
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'admin.owner_only');
      expect(store.resumptions, isEmpty);
    });

    test('a player is refused', () async {
      final response = await call(
        resume_route.onRequest,
        principal: userPrincipal(),
      );

      expect(response.statusCode, isNot(HttpStatus.ok));
      expect(store.resumptions, isEmpty);
    });

    test('a malformed room id is refused', () async {
      final response = await call(resume_route.onRequest, duelId: 'nope');

      expect(response.statusCode, isNot(HttpStatus.ok));
      expect(store.resumptions, isEmpty);
    });

    test('an unwired root answers 503 and any other method 405', () async {
      final unwired = await call(resume_route.onRequest, wired: false);
      expect(unwired.statusCode, HttpStatus.serviceUnavailable);
      expect((await decodeBody(unwired))['code'], 'friend_duels.unavailable');

      final get = await call(resume_route.onRequest, method: HttpMethod.get);
      expect(get.statusCode, HttpStatus.methodNotAllowed);
    });
  });

  group('delete', () {
    test('the owner deletes a room and is recorded', () async {
      store.room = _room();

      final response = await call(delete_route.onRequest);

      expect(response.statusCode, HttpStatus.ok);
      expect(await decodeBody(response), {'deleted': true});
      expect(store.deletions, [const UserId(kAdminId)]);
      expect(store.resumptions, isEmpty);
    });

    test('a suspended room can be deleted', () async {
      final response = await call(delete_route.onRequest);

      expect(response.statusCode, HttpStatus.ok);
      expect(store.deletions, hasLength(1));
    });

    test('a room in any status can be deleted', () async {
      for (final status in FriendDuelStatus.values) {
        store.room = _room(status: status);

        final response = await call(delete_route.onRequest);

        expect(response.statusCode, HttpStatus.ok, reason: status.name);
      }
      expect(store.deletions, hasLength(FriendDuelStatus.values.length));
    });

    test('the owner deletes while the players are paused', () async {
      final response = await call(
        delete_route.onRequest,
        switches: const _Closed(),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(store.deletions, hasLength(1));
    });

    test('a deleted room is refused', () async {
      store.room = _room(deletedAt: DateTime.utc(2026, 12, 11));

      final response = await call(delete_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'friend_duel.deleted');
      expect(store.deletions, isEmpty);
    });

    test('a missing room is not found', () async {
      store.room = null;

      final response = await call(delete_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'friend_duel.not_found');
      expect(store.deletions, isEmpty);
    });

    test('an admin who is not the owner is refused', () async {
      final response = await call(
        delete_route.onRequest,
        principal: otherAdmin,
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'admin.owner_only');
      expect(store.deletions, isEmpty);
    });

    test('a player is refused', () async {
      final response = await call(
        delete_route.onRequest,
        principal: userPrincipal(),
      );

      expect(response.statusCode, isNot(HttpStatus.ok));
      expect(store.deletions, isEmpty);
    });

    test('a malformed room id is refused', () async {
      final response = await call(delete_route.onRequest, duelId: 'nope');

      expect(response.statusCode, isNot(HttpStatus.ok));
      expect(store.deletions, isEmpty);
    });

    test('an unwired root answers 503 and any other method 405', () async {
      final unwired = await call(delete_route.onRequest, wired: false);
      expect(unwired.statusCode, HttpStatus.serviceUnavailable);

      final get = await call(delete_route.onRequest, method: HttpMethod.get);
      expect(get.statusCode, HttpStatus.methodNotAllowed);

      final del = await call(delete_route.onRequest, method: HttpMethod.delete);
      expect(del.statusCode, HttpStatus.methodNotAllowed);
    });
  });
}
