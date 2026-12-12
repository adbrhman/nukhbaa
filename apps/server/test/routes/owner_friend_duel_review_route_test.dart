import 'dart:io';
import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/owner/friend-duels/[duelId]/approve.dart' as approve_route;
// ignore: always_use_package_imports
import '../../routes/owner/friend-duels/[duelId]/reject.dart' as reject_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _otherAdmin = '0c0c0c0c-0c0c-4c0c-8c0c-0c0c0c0c0c0c';

String _player(int n) =>
    'bbbbbbbb-0000-0000-0000-${n.toString().padLeft(12, '0')}';

/// Only the reads and the two writes these routes reach.
final class _Store implements FriendDuelStore {
  FriendDuel? room;
  List<UserId> players = <UserId>[];
  final List<({UserId by, List<H2hDrawSeat> seats, List<int> turns})>
  approvals = [];
  final List<UserId> rejections = <UserId>[];
  AppError? approveRefusal;

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      Result.ok(players);

  @override
  Future<Result<FriendDuel>> approve({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
    required List<H2hDrawSeat> seats,
    required List<int> turns,
  }) async {
    final AppError? error = approveRefusal;
    if (error != null) return Result.err(error);
    approvals.add((by: by, seats: seats, turns: turns));
    return Result.ok(room!);
  }

  @override
  Future<Result<FriendDuel>> reject({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) async {
    rejections.add(by);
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
  FriendDuelStatus status = FriendDuelStatus.awaitingApproval,
  DateTime? suspendedAt,
}) => FriendDuel.fromStored(
  id: (FriendDuelId.tryParse(_duelId) as Ok<FriendDuelId>).value,
  groupId: const GroupId(kGroupId),
  creatorId: UserId(_player(1)),
  name: 'Room',
  size: 10,
  status: status,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: suspendedAt,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 10),
);

List<UserId> _players(int count) => [
  for (var i = 1; i <= count; i++) UserId(_player(i)),
];

// NKfdl20c
/// POST `/owner/friend-duels/{duelId}/approve` and `.../reject` through the
/// real use-case. The owner seat is the harness admin; the owner gate itself
/// is `/owner`'s middleware and is tested with it.
void main() {
  late _Store store;

  setUp(() {
    store = _Store()
      ..room = _room()
      ..players = _players(10);
  });

  CompositionRoot rootWith({bool wired = true, OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        reviewFriendDuel: wired
            ? ReviewFriendDuel(
                store: store,
                owners: const _Seats(),
                clock: FixedClock(DateTime.utc(2026, 12, 12)),
                random: Random(7),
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

  group('approve', () {
    test('the owner approves a full room and the draw is stored', () async {
      final response = await call(approve_route.onRequest);

      expect(response.statusCode, HttpStatus.ok);
      expect(await decodeBody(response), {'approved': true});
      expect(store.approvals, hasLength(1));
      final approval = store.approvals.single;
      expect(approval.by, const UserId(kAdminId));
      expect(approval.seats, hasLength(10));
      expect(approval.turns, hasLength(9));
      expect(store.rejections, isEmpty);
    });

    test('the owner approves while the players are paused', () async {
      final response = await call(
        approve_route.onRequest,
        switches: const _Closed(),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(store.approvals, hasLength(1));
    });

    test('a room that is not full is refused and nothing is written', () async {
      store.players = _players(9);

      final response = await call(approve_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'friend_duel.not_full');
      expect(store.approvals, isEmpty);
    });

    test('players who changed under the draw are refused', () async {
      store.approveRefusal = const AppError.invariant(
        'friend_duel.players_changed',
        'The players changed',
      );

      final response = await call(approve_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect(
        (await decodeBody(response))['code'],
        'friend_duel.players_changed',
      );
    });

    test('a room that is not waiting for the owner is refused', () async {
      store.room = _room(status: FriendDuelStatus.gathering);

      final response = await call(approve_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect(
        (await decodeBody(response))['code'],
        'friend_duel.not_awaiting_approval',
      );
      expect(store.approvals, isEmpty);
    });

    test('a suspended room is refused', () async {
      store.room = _room(suspendedAt: DateTime.utc(2026, 12, 11));

      final response = await call(approve_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'friend_duel.suspended');
    });

    test('a missing room is not found', () async {
      store.room = null;

      final response = await call(approve_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'friend_duel.not_found');
    });

    test('an admin who is not the owner is refused', () async {
      final response = await call(
        approve_route.onRequest,
        principal: otherAdmin,
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'admin.owner_only');
      expect(store.approvals, isEmpty);
    });

    test('a player is refused', () async {
      final response = await call(
        approve_route.onRequest,
        principal: userPrincipal(),
      );

      expect(response.statusCode, isNot(HttpStatus.ok));
      expect(store.approvals, isEmpty);
    });

    test('a malformed room id is refused', () async {
      final response = await call(approve_route.onRequest, duelId: 'nope');

      expect(response.statusCode, isNot(HttpStatus.ok));
      expect(store.approvals, isEmpty);
    });

    test('an unwired root answers 503 and any other method 405', () async {
      final unwired = await call(approve_route.onRequest, wired: false);
      expect(unwired.statusCode, HttpStatus.serviceUnavailable);
      expect((await decodeBody(unwired))['code'], 'friend_duels.unavailable');

      final get = await call(approve_route.onRequest, method: HttpMethod.get);
      expect(get.statusCode, HttpStatus.methodNotAllowed);
    });
  });

  group('reject', () {
    test('the owner rejects a room and is recorded as the reviewer', () async {
      final response = await call(reject_route.onRequest);

      expect(response.statusCode, HttpStatus.ok);
      expect(await decodeBody(response), {'rejected': true});
      expect(store.rejections, [const UserId(kAdminId)]);
      expect(store.approvals, isEmpty);
    });

    test('the owner rejects while the players are paused', () async {
      final response = await call(
        reject_route.onRequest,
        switches: const _Closed(),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(store.rejections, hasLength(1));
    });

    test('a room that is not waiting for the owner is refused', () async {
      store.room = _room(status: FriendDuelStatus.running);

      final response = await call(reject_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect(
        (await decodeBody(response))['code'],
        'friend_duel.not_awaiting_approval',
      );
      expect(store.rejections, isEmpty);
    });

    test('a suspended room is refused', () async {
      store.room = _room(suspendedAt: DateTime.utc(2026, 12, 11));

      final response = await call(reject_route.onRequest);

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'friend_duel.suspended');
      expect(store.rejections, isEmpty);
    });

    test('an admin who is not the owner is refused', () async {
      final response = await call(
        reject_route.onRequest,
        principal: otherAdmin,
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'admin.owner_only');
      expect(store.rejections, isEmpty);
    });

    test('an unwired root answers 503 and any other method 405', () async {
      final unwired = await call(reject_route.onRequest, wired: false);
      expect(unwired.statusCode, HttpStatus.serviceUnavailable);

      final get = await call(reject_route.onRequest, method: HttpMethod.get);
      expect(get.statusCode, HttpStatus.methodNotAllowed);
    });
  });
}
