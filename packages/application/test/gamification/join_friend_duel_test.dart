import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _creator = 'aaaaaaaa-0000-0000-0000-000000000001';
const _joiner = 'aaaaaaaa-0000-0000-0000-000000000002';
const _stranger = 'aaaaaaaa-0000-0000-0000-000000000003';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _otherDuelId = '44444444-4444-4444-4444-444444444444';
const _membershipId = '22222222-2222-2222-2222-222222222222';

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

final class _Owners implements OwnerNotices {
  final List<({String title, String body})> told = [];
  bool fails = false;

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async {
    told.add((title: title, body: body));
    return fails
        ? const Result.err(AppError.transient('db.down', 'Down'))
        : const Result.ok(null);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// A harness whose room holds [seated] players (the creator included); the
/// group has one member besides them, the joiner.
({
  JoinFriendDuel useCase,
  InMemoryFriendDuelStore store,
  InMemoryGroupRepository groups,
  _Owners owners,
})
_harness({FriendDuel? room, int seated = 1}) {
  final groups = InMemoryGroupRepository();
  final membership = GroupMembership.join(
    id: const GroupMembershipId(_membershipId),
    groupId: const GroupId(_groupId),
    userId: const UserId(_joiner),
    joinedAt: DateTime.utc(2026, 7, 1),
  );
  groups.seedMembership((membership as Ok<GroupMembership>).value);
  final store = InMemoryFriendDuelStore();
  store.rooms.add(room ?? _room());
  store.players[_duelId] = <String>[
    _creator,
    for (var i = 1; i < seated; i++) _filler(i),
  ];
  final owners = _Owners();
  final useCase = JoinFriendDuel(
    owners: owners,
    groups: groups,
    store: store,
    clock: FakeClock(),
  );
  return (useCase: useCase, store: store, groups: groups, owners: owners);
}

void main() {
  group('JoinFriendDuel', () {
    test('a group member takes a seat and the room keeps gathering', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.id.value, _duelId);
      expect(duel.status, FriendDuelStatus.gathering);
      expect(h.store.players[_duelId], [_creator, _joiner]);
      expect(h.store.actions, ['joined:$_duelId:$_joiner']);
      expect(h.store.lastAt, DateTime.utc(2026, 7, 11, 12));
      expect(h.owners.told, isEmpty);
    });

    test('the last seat fills the room and sends it to the owner', () async {
      final h = _harness(seated: 9);
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.status, FriendDuelStatus.awaitingApproval);
      expect(h.store.rooms.single.status, FriendDuelStatus.awaitingApproval);
      expect(h.store.players[_duelId], hasLength(10));
      expect(h.store.actions, [
        'joined:$_duelId:$_joiner',
        'filled:$_duelId:$_joiner',
      ]);
      expect(h.owners.told.single.body, contains('Friday Duel'));
    });

    test('a failed notice does not fail the join', () async {
      final h = _harness(seated: 9);
      h.owners.fails = true;
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      expect(result, isA<Ok<FriendDuel>>());
      expect(h.owners.told, hasLength(1));
    });

    test(
      'a user outside the group sees no such room and takes no seat',
      () async {
        final h = _harness();
        final result = await h.useCase.call(
          principal: principalUser(userId: _stranger),
          duelId: _duelId,
        );
        final error = (result as Err<FriendDuel>).error;
        expect(error.code, 'friend_duel.not_found');
        expect(error.kind, ErrorKind.invariant);
        expect(h.store.players[_duelId], [_creator]);
        expect(h.store.actions, isEmpty);
      },
    );

    test('an unknown room is not found', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _otherDuelId,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.not_found');
    });

    test('a malformed room id is a validation error', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: 'not-a-uuid',
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.validation);
      expect(h.store.actions, isEmpty);
    });

    test('a deleted room is not found', () async {
      final deleted = _room().delete(DateTime.utc(2026, 7, 5));
      final h = _harness(room: (deleted as Ok<FriendDuel>).value);
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.not_found');
      expect(h.store.players[_duelId], [_creator]);
    });

    test('a suspended room takes no players', () async {
      final suspended = _room().suspend(DateTime.utc(2026, 7, 5));
      final h = _harness(room: (suspended as Ok<FriendDuel>).value);
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.suspended');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.players[_duelId], [_creator]);
    });

    test('a room that is no longer gathering takes no players', () async {
      final full = _room().markFull();
      final h = _harness(room: (full as Ok<FriendDuel>).value, seated: 10);
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_gathering');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.players[_duelId], hasLength(10));
    });

    test('a player cannot take a second seat', () async {
      final h = _harness();
      final first = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      expect(first, isA<Ok<FriendDuel>>());
      final second = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      final error = (second as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.already_member');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.players[_duelId], [_creator, _joiner]);
    });

    test(
      'a failed read of the room is returned and nothing is stored',
      () async {
        final h = _harness();
        h.store.failFindWith = const AppError.transient('db.down', 'Down');
        final result = await h.useCase.call(
          principal: principalUser(userId: _joiner),
          duelId: _duelId,
        );
        expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
        expect(h.store.actions, isEmpty);
      },
    );

    test(
      'a failed membership read is returned and nothing is stored',
      () async {
        final h = _harness();
        h.groups.failNextWith(
          const AppError.transient('db.down', 'Database unreachable'),
        );
        final result = await h.useCase.call(
          principal: principalUser(userId: _joiner),
          duelId: _duelId,
        );
        expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
        expect(h.store.players[_duelId], [_creator]);
      },
    );

    test('a store failure on the seat is returned as it came', () async {
      final h = _harness();
      h.store.failWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: principalUser(userId: _joiner),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.players[_duelId], [_creator]);
    });
  });
}
