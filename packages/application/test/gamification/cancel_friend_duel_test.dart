import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _creator = 'aaaaaaaa-0000-0000-0000-000000000001';
const _member = 'aaaaaaaa-0000-0000-0000-000000000002';
const _stranger = 'aaaaaaaa-0000-0000-0000-000000000003';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _otherDuelId = '44444444-4444-4444-4444-444444444444';
const _membershipId = '22222222-2222-2222-2222-222222222222';
const _owner = '00000000-0000-4000-8341-0000000000aa';

String _filler(int n) =>
    'bbbbbbbb-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuel _room() {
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

FriendDuel _full() => (_room().markFull() as Ok<FriendDuel>).value;

FriendDuel _running() =>
    (_full().approve(by: const UserId(_owner), at: DateTime.utc(2026, 7, 5))
            as Ok<FriendDuel>)
        .value;

/// A harness whose room holds [seated] players (the creator included); the
/// group has one member, [_member], who is not the creator. The creator is
/// not a member of the group: they left it and kept the room.
({
  CancelFriendDuel useCase,
  InMemoryFriendDuelStore store,
  InMemoryGroupRepository groups,
})
_harness({FriendDuel? room, int seated = 1}) {
  final groups = InMemoryGroupRepository();
  final membership = GroupMembership.join(
    id: const GroupMembershipId(_membershipId),
    groupId: const GroupId(_groupId),
    userId: const UserId(_member),
    joinedAt: DateTime.utc(2026, 7, 1),
  );
  groups.seedMembership((membership as Ok<GroupMembership>).value);
  final store = InMemoryFriendDuelStore();
  store.rooms.add(room ?? _room());
  store.players[_duelId] = <String>[
    _creator,
    for (var i = 1; i < seated; i++) _filler(i),
  ];
  final useCase = CancelFriendDuel(
    groups: groups,
    store: store,
    clock: FakeClock(),
  );
  return (useCase: useCase, store: store, groups: groups);
}

void main() {
  group('CancelFriendDuel', () {
    test('the creator cancels a gathering room', () async {
      final h = _harness(seated: 4);
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.status, FriendDuelStatus.cancelled);
      expect(h.store.rooms.single.status, FriendDuelStatus.cancelled);
      expect(h.store.actions, ['cancelled:$_duelId:$_creator']);
      expect(h.store.lastAt, DateTime.utc(2026, 7, 11, 12));
      expect(h.store.players[_duelId], hasLength(4));
    });

    test('the creator cancels a full room waiting for the owner', () async {
      final h = _harness(room: _full(), seated: 10);
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      expect(
        (result as Ok<FriendDuel>).value.status,
        FriendDuelStatus.cancelled,
      );
      expect(h.store.actions, ['cancelled:$_duelId:$_creator']);
    });

    test('a cancelled room frees its creator to open another', () async {
      final h = _harness();
      final cancelled = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      expect(cancelled, isA<Ok<FriendDuel>>());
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

    test(
      'a creator who left the group still cancels, without a membership read',
      () async {
        final h = _harness();
        h.groups.failNextWith(
          const AppError.transient('db.down', 'Database unreachable'),
        );
        final result = await h.useCase.call(
          principal: principalUser(userId: _creator),
          duelId: _duelId,
        );
        expect(result, isA<Ok<FriendDuel>>());
      },
    );

    test('another member of the group is refused as not the creator', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _member),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_creator');
      expect(error.kind, ErrorKind.authorization);
      expect(h.store.rooms.single.status, FriendDuelStatus.gathering);
      expect(h.store.actions, isEmpty);
    });

    test('a user outside the group sees no such room', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _stranger),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_found');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.rooms.single.status, FriendDuelStatus.gathering);
      expect(h.store.actions, isEmpty);
    });

    test('an unknown room is not found', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _otherDuelId,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.not_found');
    });

    test('a malformed room id is a validation error', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: 'not-a-uuid',
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.validation);
      expect(h.store.actions, isEmpty);
    });

    test('a deleted room is not found, even for its creator', () async {
      final deleted = _room().delete(DateTime.utc(2026, 7, 5));
      final h = _harness(room: (deleted as Ok<FriendDuel>).value);
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.not_found');
      expect(h.store.actions, isEmpty);
    });

    test('a suspended room is not cancelled', () async {
      final suspended = _room().suspend(DateTime.utc(2026, 7, 5));
      final h = _harness(room: (suspended as Ok<FriendDuel>).value);
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.suspended');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.rooms.single.status, FriendDuelStatus.gathering);
    });

    test('a room the owner approved can no longer be cancelled', () async {
      final h = _harness(room: _running(), seated: 10);
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_cancellable');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.rooms.single.status, FriendDuelStatus.running);
      expect(h.store.actions, isEmpty);
    });

    test('a room already cancelled cannot be cancelled again', () async {
      final h = _harness();
      final first = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      expect(first, isA<Ok<FriendDuel>>());
      final second = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      expect(
        (second as Err<FriendDuel>).error.code,
        'friend_duel.not_cancellable',
      );
      expect(h.store.actions, ['cancelled:$_duelId:$_creator']);
    });

    test('a failed read of the room is returned', () async {
      final h = _harness();
      h.store.failFindWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.actions, isEmpty);
    });

    test('a failed membership read is returned for another caller', () async {
      final h = _harness();
      h.groups.failNextWith(
        const AppError.transient('db.down', 'Database unreachable'),
      );
      final result = await h.useCase.call(
        principal: principalUser(userId: _member),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.actions, isEmpty);
    });

    test(
      'a store failure on the cancellation is returned as it came',
      () async {
        final h = _harness();
        h.store.failWith = const AppError.transient('db.down', 'Down');
        final result = await h.useCase.call(
          principal: principalUser(userId: _creator),
          duelId: _duelId,
        );
        expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
        expect(h.store.rooms.single.status, FriendDuelStatus.gathering);
      },
    );
  });
}
