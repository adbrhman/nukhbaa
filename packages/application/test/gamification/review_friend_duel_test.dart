import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _creator = 'aaaaaaaa-0000-0000-0000-000000000001';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _otherDuelId = '44444444-4444-4444-4444-444444444444';
const _owner = '00000000-0000-4000-8341-0000000000aa';
const _admin = '00000000-0000-4000-8341-0000000000bb';
const _player = '00000000-0000-4000-8341-0000000000cc';
const _newcomer = 'cccccccc-0000-0000-0000-000000000001';

String _filler(int n) =>
    'bbbbbbbb-0000-0000-0000-${n.toString().padLeft(12, '0')}';

/// The seats: [_owner] holds one; [fails] breaks every lookup.
final class _Seats implements OwnerNotices {
  bool fails = false;

  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(_owner));

  @override
  Future<Result<bool>> isOwner(UserId user) async => fails
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(user == const UserId(_owner));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

FriendDuel _gathering() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: const UserId(_creator),
    name: 'Friday Duel',
    size: 10,
    createdAt: DateTime.utc(2026, 7, 1),
  );
  return (created as Ok<FriendDuel>).value;
}

FriendDuel _full() => (_gathering().markFull() as Ok<FriendDuel>).value;

/// A harness whose room is [room] (full and waiting for the owner by
/// default) and holds [seated] players, the creator included.
({ReviewFriendDuel useCase, InMemoryFriendDuelStore store, _Seats seats})
_harness({FriendDuel? room, int seated = 10, int seed = 7}) {
  final store = InMemoryFriendDuelStore();
  store.rooms.add(room ?? _full());
  store.players[_duelId] = <String>[
    _creator,
    for (var i = 1; i < seated; i++) _filler(i),
  ];
  final seats = _Seats();
  final useCase = ReviewFriendDuel(
    store: store,
    owners: seats,
    clock: FakeClock(),
    random: Random(seed),
  );
  return (useCase: useCase, store: store, seats: seats);
}

AuthenticatedUser _ownerPrincipal() =>
    principalUser(userId: _owner, role: PlatformRole.admin);

void main() {
  group('ReviewFriendDuel approve', () {
    test('the owner approves: the room runs and the draw is stored', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.status, FriendDuelStatus.running);
      expect(duel.approvedBy, const UserId(_owner));
      expect(duel.approvedAt, DateTime.utc(2026, 7, 11, 12));
      expect(h.store.rooms.single.status, FriendDuelStatus.running);
      expect(h.store.actions, ['approved:$_duelId:$_owner']);
      expect(h.store.lastAt, DateTime.utc(2026, 7, 11, 12));
    });

    test('every player gets one seat of the room', () async {
      final h = _harness();
      await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      final slots = h.store.slots[_duelId]!;
      expect(slots.keys.toSet(), h.store.players[_duelId]!.toSet());
      expect(slots.values.toSet(), {for (var s = 0; s < 10; s++) s});
    });

    test('the round order covers the turns of the circle once each', () async {
      final h = _harness();
      await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      final turns = h.store.drawnTurns[_duelId]!;
      expect(turns, hasLength(9));
      expect(turns.toSet(), {for (var t = 1; t <= 9; t++) t});
    });

    test('the stored draw plays every pair of players once', () async {
      final h = _harness();
      await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      final seats = <H2hDrawSeat>[
        for (final entry in h.store.slots[_duelId]!.entries)
          H2hDrawSeat(userId: UserId(entry.key), slot: entry.value),
      ];
      final schedule = FriendDuelPolicy.schedule(
        seats: seats,
        turns: h.store.drawnTurns[_duelId]!,
      );
      final pairings = (schedule as Ok<List<FriendDuelPairing>>).value;
      expect(pairings, hasLength(45));
      final pairs = <String>{
        for (final pairing in pairings)
          ([pairing.first.value, pairing.second.value]..sort()).join('|'),
      };
      expect(pairs, hasLength(45));
    });

    test('the same random source draws the same room', () async {
      final first = _harness();
      final second = _harness();
      await first.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      await second.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect(first.store.slots[_duelId], second.store.slots[_duelId]);
      expect(first.store.drawnTurns[_duelId], second.store.drawnTurns[_duelId]);
    });

    test('a room with fewer players than seats is not drawn', () async {
      final h = _harness(seated: 9);
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_full');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.rooms.single.status, FriendDuelStatus.awaitingApproval);
      expect(h.store.slots, isEmpty);
      expect(h.store.actions, isEmpty);
    });

    test(
      'a room whose players changed after the draw is refused whole',
      () async {
        final h = _harness();
        h.store.beforeApprove = () {
          h.store.players[_duelId]!
            ..removeLast()
            ..add(_newcomer);
        };
        final result = await h.useCase.call(
          principal: _ownerPrincipal(),
          duelId: _duelId,
          decision: FriendDuelReviewDecision.approve,
        );
        final error = (result as Err<FriendDuel>).error;
        expect(error.code, 'friend_duel.players_changed');
        expect(error.kind, ErrorKind.invariant);
        expect(h.store.rooms.single.status, FriendDuelStatus.awaitingApproval);
        expect(h.store.slots, isEmpty);
        expect(h.store.drawnTurns, isEmpty);
        expect(h.store.actions, isEmpty);
      },
    );

    test('a room that is still gathering is not approved', () async {
      final h = _harness(room: _gathering());
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_awaiting_approval');
      expect(h.store.slots, isEmpty);
    });

    test('a room that already runs is not approved again', () async {
      final h = _harness();
      final first = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect(first, isA<Ok<FriendDuel>>());
      final second = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect(
        (second as Err<FriendDuel>).error.code,
        'friend_duel.not_awaiting_approval',
      );
      expect(h.store.actions, ['approved:$_duelId:$_owner']);
    });

    test(
      'a store failure on the approval is returned, nothing written',
      () async {
        final h = _harness();
        h.store.failWith = const AppError.transient('db.down', 'Down');
        final result = await h.useCase.call(
          principal: _ownerPrincipal(),
          duelId: _duelId,
          decision: FriendDuelReviewDecision.approve,
        );
        expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
        expect(h.store.rooms.single.status, FriendDuelStatus.awaitingApproval);
        expect(h.store.slots, isEmpty);
        expect(h.store.actions, isEmpty);
      },
    );
  });

  group('ReviewFriendDuel reject', () {
    test('the owner rejects: the room ends and nothing is drawn', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.reject,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.status, FriendDuelStatus.rejected);
      expect(duel.approvedBy, isNull);
      expect(h.store.rooms.single.status, FriendDuelStatus.rejected);
      expect(h.store.actions, ['rejected:$_duelId:$_owner']);
      expect(h.store.slots, isEmpty);
      expect(h.store.drawnTurns, isEmpty);
    });

    test('a rejected room frees its creator to open another', () async {
      final h = _harness();
      await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.reject,
      );
      final again = FriendDuel.create(
        id: const FriendDuelId(_otherDuelId),
        groupId: const GroupId(_groupId),
        creatorId: const UserId(_creator),
        name: 'Second Duel',
        size: 12,
        createdAt: DateTime.utc(2026, 7, 11),
      );
      final stored = await h.store.createWithCreator(
        (again as Ok<FriendDuel>).value,
      );
      expect(stored, isA<Ok<void>>());
    });

    test('a room that is still gathering is not rejected', () async {
      final h = _harness(room: _gathering(), seated: 4);
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.reject,
      );
      expect(
        (result as Err<FriendDuel>).error.code,
        'friend_duel.not_awaiting_approval',
      );
      expect(h.store.rooms.single.status, FriendDuelStatus.gathering);
    });

    test('a store failure on the rejection is returned as it came', () async {
      final h = _harness();
      h.store.failWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.reject,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.rooms.single.status, FriendDuelStatus.awaitingApproval);
    });
  });

  group('ReviewFriendDuel who and which room', () {
    test('an admin without an owner seat is refused', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _admin, role: PlatformRole.admin),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'admin.owner_only');
      expect(h.store.rooms.single.status, FriendDuelStatus.awaitingApproval);
      expect(h.store.actions, isEmpty);
    });

    test('a player is refused by the role gate', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.reject,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'auth.insufficient_role');
      expect(error.kind, ErrorKind.authorization);
      expect(h.store.actions, isEmpty);
    });

    test('a failed seat lookup refuses, it fails closed', () async {
      final h = _harness();
      h.seats.fails = true;
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect((result as Err<FriendDuel>).error.code, 'admin.owner_only');
      expect(h.store.actions, isEmpty);
    });

    test('a malformed room id is a validation error', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: 'not-a-uuid',
        decision: FriendDuelReviewDecision.approve,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.validation);
    });

    test('an unknown room is not found', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _otherDuelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.not_found');
    });

    test('a deleted room is refused as deleted', () async {
      final deleted = _full().delete(DateTime.utc(2026, 7, 5));
      final h = _harness(room: (deleted as Ok<FriendDuel>).value);
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.deleted');
      expect(h.store.actions, isEmpty);
    });

    test('a suspended room is reviewed only after it resumes', () async {
      final suspended = _full().suspend(DateTime.utc(2026, 7, 5));
      final h = _harness(room: (suspended as Ok<FriendDuel>).value);
      final refused = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect((refused as Err<FriendDuel>).error.code, 'friend_duel.suspended');
      expect(h.store.slots, isEmpty);
    });

    test('a failed read of the room is returned', () async {
      final h = _harness();
      h.store.failFindWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        decision: FriendDuelReviewDecision.approve,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.actions, isEmpty);
    });
  });
}
