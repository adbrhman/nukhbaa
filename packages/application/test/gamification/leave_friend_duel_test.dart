import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _creator = 'aaaaaaaa-0000-0000-0000-000000000001';
const _player = 'aaaaaaaa-0000-0000-0000-000000000002';
const _stranger = 'aaaaaaaa-0000-0000-0000-000000000003';
const _owner = 'aaaaaaaa-0000-0000-0000-000000000009';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _otherDuelId = '44444444-4444-4444-4444-444444444444';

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

/// A harness whose room holds [seated] players: the creator, [_player] and
/// fillers. The group is not seeded: leaving never asks for it.
({LeaveFriendDuel useCase, InMemoryFriendDuelStore store}) _harness({
  FriendDuel? room,
  int seated = 2,
}) {
  final store = InMemoryFriendDuelStore();
  store.rooms.add(room ?? _room());
  store.players[_duelId] = <String>[
    _creator,
    _player,
    for (var i = 2; i < seated; i++) _filler(i),
  ];
  final useCase = LeaveFriendDuel(store: store, clock: FakeClock());
  return (useCase: useCase, store: store);
}

void main() {
  group('LeaveFriendDuel', () {
    test('a player leaves a gathering room and frees the seat', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.status, FriendDuelStatus.gathering);
      expect(h.store.players[_duelId], [_creator]);
      expect(h.store.actions, ['left:$_duelId:$_player']);
      expect(h.store.lastAt, DateTime.utc(2026, 7, 11, 12));
    });

    test(
      'leaving a full room before the review sends it back to gathering',
      () async {
        final full = _room().markFull();
        final h = _harness(room: (full as Ok<FriendDuel>).value, seated: 10);
        final result = await h.useCase.call(
          principal: principalUser(userId: _player),
          duelId: _duelId,
        );
        final duel = (result as Ok<FriendDuel>).value;
        expect(duel.status, FriendDuelStatus.gathering);
        expect(h.store.rooms.single.status, FriendDuelStatus.gathering);
        expect(h.store.players[_duelId], hasLength(9));
        expect(h.store.players[_duelId], isNot(contains(_player)));
      },
    );

    test('a player who left the group can still leave the room', () async {
      // The harness has no group at all: the use-case never reads one.
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
      );
      expect(result, isA<Ok<FriendDuel>>());
    });

    test('the creator cannot leave their own room', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.creator_cannot_leave');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.players[_duelId], [_creator, _player]);
      expect(h.store.actions, isEmpty);
    });

    test('a user who is not in the room is refused', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _stranger),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_member');
      expect(error.kind, ErrorKind.authorization);
      expect(h.store.players[_duelId], [_creator, _player]);
    });

    test('a room the owner approved keeps its seats', () async {
      final full = _room().markFull();
      final running = (full as Ok<FriendDuel>).value.approve(
        by: const UserId(_owner),
        at: DateTime.utc(2026, 7, 5),
      );
      final h = _harness(room: (running as Ok<FriendDuel>).value, seated: 10);
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_leavable');
      expect(error.kind, ErrorKind.invariant);
      expect(h.store.players[_duelId], hasLength(10));
    });

    test('a suspended room does not change', () async {
      final suspended = _room().suspend(DateTime.utc(2026, 7, 5));
      final h = _harness(room: (suspended as Ok<FriendDuel>).value);
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.code, 'friend_duel.suspended');
      expect(h.store.players[_duelId], [_creator, _player]);
    });

    test('a deleted or unknown room is not found', () async {
      final deleted = _room().delete(DateTime.utc(2026, 7, 5));
      final gone = _harness(room: (deleted as Ok<FriendDuel>).value);
      final deletedResult = await gone.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
      );
      expect(
        (deletedResult as Err<FriendDuel>).error.code,
        'friend_duel.not_found',
      );
      final h = _harness();
      final unknown = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _otherDuelId,
      );
      expect((unknown as Err<FriendDuel>).error.code, 'friend_duel.not_found');
      expect(h.store.players[_duelId], [_creator, _player]);
    });

    test('a malformed room id is a validation error', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: 'not-a-uuid',
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.validation);
      expect(h.store.actions, isEmpty);
    });

    test('a failed read of the room is returned and nothing changes', () async {
      final h = _harness();
      h.store.failFindWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.players[_duelId], [_creator, _player]);
    });

    test('a store failure on the departure is returned as it came', () async {
      final h = _harness();
      h.store.failWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
        duelId: _duelId,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
      expect(h.store.players[_duelId], [_creator, _player]);
    });
  });
}
