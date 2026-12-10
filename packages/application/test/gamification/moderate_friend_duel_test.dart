import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _creator = 'aaaaaaaa-0000-0000-0000-000000000001';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _owner = '00000000-0000-4000-8341-0000000000aa';
const _admin = '00000000-0000-4000-8341-0000000000bb';
const _player = '00000000-0000-4000-8341-0000000000cc';

final DateTime _now = DateTime.utc(2026, 7, 11, 12);
final DateTime _earlier = DateTime.utc(2026, 7, 2);

FriendDuel _value(Result<FriendDuel> result) =>
    (result as Ok<FriendDuel>).value;

FriendDuel _gathering() => _value(
  FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: const UserId(_creator),
    name: 'Friday Duel',
    size: 10,
    createdAt: DateTime.utc(2026, 7, 1),
  ),
);

FriendDuel _suspended() => _value(_gathering().suspend(_earlier));

FriendDuel _deleted() => _value(_gathering().delete(_earlier));

FriendDuel _cancelled() => _value(_gathering().cancel());

/// A harness whose store holds [room] (a gathering room by default), or no
/// room at all when [empty].
({
  ModerateFriendDuel useCase,
  InMemoryFriendDuelStore store,
  FriendDuelOwnerSeats seats,
})
_harness({FriendDuel? room, bool empty = false}) {
  final store = InMemoryFriendDuelStore();
  if (!empty) {
    store.rooms.add(room ?? _gathering());
  }
  final seats = FriendDuelOwnerSeats(_owner);
  final useCase = ModerateFriendDuel(
    store: store,
    owners: seats,
    clock: FakeClock(),
  );
  return (useCase: useCase, store: store, seats: seats);
}

AuthenticatedUser _ownerPrincipal() =>
    principalUser(userId: _owner, role: PlatformRole.admin);

void main() {
  group('ModerateFriendDuel suspend', () {
    test('the owner suspends: the status stays, the time is stored', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.suspend,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.isSuspended, isTrue);
      expect(duel.suspendedAt, _now);
      expect(duel.status, FriendDuelStatus.gathering);
      expect(h.store.rooms.single.suspendedAt, _now);
      expect(h.store.actions, ['suspended:$_duelId:$_owner']);
      expect(h.store.lastAt, _now);
    });

    test('a suspended room cannot be suspended again', () async {
      final h = _harness(room: _suspended());
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.suspend,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.already_suspended');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.rooms.single.suspendedAt, _earlier);
      expect(h.store.actions, isEmpty);
    });

    test('a cancelled room cannot be suspended', () async {
      final h = _harness(room: _cancelled());
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.suspend,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.not_open');
      expect(h.store.rooms.single.isSuspended, isFalse);
      expect(h.store.actions, isEmpty);
    });
  });

  group('ModerateFriendDuel resume', () {
    test('the owner resumes: the room is live again', () async {
      final h = _harness(room: _suspended());
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.resume,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.isSuspended, isFalse);
      expect(duel.status, FriendDuelStatus.gathering);
      expect(h.store.rooms.single.isSuspended, isFalse);
      expect(h.store.actions, ['resumed:$_duelId:$_owner']);
    });

    test('a room that is not suspended cannot be resumed', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.resume,
      );
      expect(
        (result as Err<FriendDuel>).error.code,
        'friend_duel.not_suspended',
      );
      expect(h.store.actions, isEmpty);
    });
  });

  group('ModerateFriendDuel delete', () {
    test('the owner deletes: the room is hidden, its row stays', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.delete,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.isDeleted, isTrue);
      expect(duel.deletedAt, _now);
      expect(h.store.rooms, hasLength(1));
      expect(h.store.rooms.single.deletedAt, _now);
      expect(h.store.actions, ['deleted:$_duelId:$_owner']);
    });

    test('a room is deleted in any state', () async {
      final h = _harness(room: _cancelled());
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.delete,
      );
      expect((result as Ok<FriendDuel>).value.isDeleted, isTrue);
    });

    test('a suspended room is deleted and stays marked suspended', () async {
      final h = _harness(room: _suspended());
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.delete,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.isDeleted, isTrue);
      expect(duel.suspendedAt, _earlier);
    });
  });

  group('ModerateFriendDuel the room', () {
    for (final action in FriendDuelModeration.values) {
      test('a deleted room refuses $action', () async {
        final h = _harness(room: _deleted());
        final result = await h.useCase.call(
          principal: _ownerPrincipal(),
          duelId: _duelId,
          action: action,
        );
        final error = (result as Err<FriendDuel>).error;
        expect(error.code, 'friend_duel.deleted');
        expect(error.kind, ErrorKind.invariant);
        expect(h.store.rooms.single.deletedAt, _earlier);
        expect(h.store.actions, isEmpty);
      });
    }

    test('a missing room is not found', () async {
      final h = _harness(empty: true);
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.suspend,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.not_found');
      expect(h.store.actions, isEmpty);
    });

    test('a malformed room id is a validation error', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: 'not-an-id',
        action: FriendDuelModeration.suspend,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.validation);
      expect(h.store.actions, isEmpty);
    });
  });

  group('ModerateFriendDuel who may', () {
    test('an admin who is not the owner is refused', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _admin, role: PlatformRole.admin),
        duelId: _duelId,
        action: FriendDuelModeration.delete,
      );
      expect((result as Err<FriendDuel>).error.code, 'admin.owner_only');
      expect(h.store.rooms.single.isDeleted, isFalse);
      expect(h.store.actions, isEmpty);
    });

    test('a player is refused by the role gate', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
        action: FriendDuelModeration.suspend,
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
        action: FriendDuelModeration.suspend,
      );
      expect((result as Err<FriendDuel>).error.code, 'admin.owner_only');
      expect(h.store.actions, isEmpty);
    });
  });

  group('ModerateFriendDuel the store', () {
    test('a failed read is passed on', () async {
      final h = _harness();
      h.store.failFindWith = const AppError.transient('db.down', 'down');
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.suspend,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.actions, isEmpty);
    });

    test('a failed write is passed on and the room stays as it was', () async {
      final h = _harness();
      h.store.failWith = const AppError.transient('db.down', 'down');
      final result = await h.useCase.call(
        principal: _ownerPrincipal(),
        duelId: _duelId,
        action: FriendDuelModeration.delete,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.rooms.single.isDeleted, isFalse);
      expect(h.store.actions, isEmpty);
    });
  });
}
