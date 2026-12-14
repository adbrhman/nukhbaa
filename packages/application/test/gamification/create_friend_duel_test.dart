import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _creator = 'aaaaaaaa-0000-0000-0000-000000000001';
const _stranger = 'aaaaaaaa-0000-0000-0000-000000000002';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _otherDuelId = '44444444-4444-4444-4444-444444444444';
const _membershipId = '22222222-2222-2222-2222-222222222222';

({
  CreateFriendDuel useCase,
  InMemoryFriendDuelStore store,
  InMemoryGroupRepository groups,
})
_harness({List<String>? ids}) {
  final groups = InMemoryGroupRepository();
  final membership = GroupMembership.join(
    id: const GroupMembershipId(_membershipId),
    groupId: const GroupId(_groupId),
    userId: const UserId(_creator),
    joinedAt: DateTime.utc(2026, 7, 1),
  );
  groups.seedMembership((membership as Ok<GroupMembership>).value);
  final store = InMemoryFriendDuelStore();
  final useCase = CreateFriendDuel(
    groups: groups,
    store: store,
    idGenerator: FakeIdGenerator(ids ?? [_duelId]),
    clock: FakeClock(),
  );
  return (useCase: useCase, store: store, groups: groups);
}

void main() {
  group('CreateFriendDuel', () {
    test(
      'a member opens a gathering room, trimmed, owned by the principal',
      () async {
        final h = _harness();
        final result = await h.useCase.call(
          principal: principalUser(userId: _creator),
          groupId: const GroupId(_groupId),
          name: '  Friday Duel  ',
          size: 10,
        );
        final duel = (result as Ok<FriendDuel>).value;
        expect(duel.id.value, _duelId);
        expect(duel.groupId.value, _groupId);
        expect(duel.creatorId.value, _creator);
        expect(duel.name, 'Friday Duel');
        expect(duel.size, 10);
        expect(duel.status, FriendDuelStatus.gathering);
        expect(duel.createdAt, DateTime.utc(2026, 7, 11, 12));
        expect(h.store.rooms, hasLength(1));
        expect(h.store.rooms.single.id.value, _duelId);
      },
    );

    test('a user outside the group is refused and nothing is stored', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _stranger),
        groupId: const GroupId(_groupId),
        name: 'Intruders',
        size: 10,
      );
      final error = (result as Err<FriendDuel>).error;
      expect(error.code, 'friend_duel.not_group_member');
      expect(error.kind, ErrorKind.authorization);
      expect(h.store.rooms, isEmpty);
    });

    test(
      'a failed membership read is returned and nothing is stored',
      () async {
        final h = _harness();
        h.groups.failNextWith(
          const AppError.transient('db.down', 'Database unreachable'),
        );
        final result = await h.useCase.call(
          principal: principalUser(userId: _creator),
          groupId: const GroupId(_groupId),
          name: 'Friday Duel',
          size: 10,
        );
        final error = (result as Err<FriendDuel>).error;
        expect(error.kind, ErrorKind.transient);
        expect(h.store.rooms, isEmpty);
      },
    );

    test(
      'an odd or out-of-range size is a validation error, checked before the group is read',
      () async {
        for (final size in [0, 8, 9, 11, 22]) {
          final h = _harness();
          final result = await h.useCase.call(
            principal: principalUser(userId: _stranger),
            groupId: const GroupId(_groupId),
            name: 'Friday Duel',
            size: size,
          );
          final error = (result as Err<FriendDuel>).error;
          expect(error.code, 'friend_duel.invalid_size', reason: 'size $size');
          expect(error.kind, ErrorKind.validation);
          expect(h.store.rooms, isEmpty);
        }
      },
    );

    test('the largest allowed size is accepted', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        groupId: const GroupId(_groupId),
        name: 'Big room',
        size: 20,
      );
      expect((result as Ok<FriendDuel>).value.size, 20);
    });

    test('an empty or over-long name is a validation error', () async {
      final h = _harness();
      final empty = await h.useCase.call(
        principal: principalUser(userId: _creator),
        groupId: const GroupId(_groupId),
        name: '   ',
        size: 10,
      );
      expect((empty as Err<FriendDuel>).error.code, 'friend_duel.name_empty');
      final long = await h.useCase.call(
        principal: principalUser(userId: _creator),
        groupId: const GroupId(_groupId),
        name: 'x' * (FriendDuel.maxNameLength + 1),
        size: 10,
      );
      expect((long as Err<FriendDuel>).error.code, 'friend_duel.name_too_long');
      expect(h.store.rooms, isEmpty);
    });

    test(
      'a second unfinished room by the same creator is refused by the store',
      () async {
        final h = _harness(ids: [_duelId, _otherDuelId]);
        final first = await h.useCase.call(
          principal: principalUser(userId: _creator),
          groupId: const GroupId(_groupId),
          name: 'First',
          size: 10,
        );
        expect(first, isA<Ok<FriendDuel>>());
        final second = await h.useCase.call(
          principal: principalUser(userId: _creator),
          groupId: const GroupId(_groupId),
          name: 'Second',
          size: 12,
        );
        final error = (second as Err<FriendDuel>).error;
        expect(error.code, 'friend_duel.creator_has_open_room');
        expect(error.kind, ErrorKind.invariant);
        expect(h.store.rooms, hasLength(1));
      },
    );

    // NKtmd09a
    test('a team room is born with its mode and team size', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        groupId: const GroupId(_groupId),
        name: 'Teams',
        size: 24,
        mode: FriendDuelMode.teams,
        teamSize: 6,
      );
      final duel = (result as Ok<FriendDuel>).value;
      expect(duel.mode, FriendDuelMode.teams);
      expect(duel.teamSize, 6);
      expect(duel.teamCount, 4);
      expect(h.store.rooms.single.mode, FriendDuelMode.teams);
    });

    // NKtlg11b3a: since tlg04cb an odd number of teams is a valid shape.
    test('an odd number of teams is accepted', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        groupId: const GroupId(_groupId),
        name: 'Teams',
        size: 18,
        mode: FriendDuelMode.teams,
        teamSize: 6,
      );
      expect((result as Ok<FriendDuel>).value.teamCount, 3);
      expect(h.store.rooms, hasLength(1));
    });

    test('a team room of a bad shape stores nothing', () async {
      const badSize = 'friend_duel.invalid_team_size';
      const badCount = 'friend_duel.invalid_team_count';
      for (final (size, teamSize, code) in [
        (12, null, badSize),
        (10, 5, badSize),
        (20, 6, badCount),
        (6, 6, badCount),
        (54, 6, badCount),
      ]) {
        final h = _harness();
        final result = await h.useCase.call(
          principal: principalUser(userId: _creator),
          groupId: const GroupId(_groupId),
          name: 'Teams',
          size: size,
          mode: FriendDuelMode.teams,
          teamSize: teamSize,
        );
        final error = (result as Err<FriendDuel>).error;
        expect(error.code, code, reason: '$size/$teamSize');
        expect(error.kind, ErrorKind.validation, reason: '$size/$teamSize');
        expect(h.store.rooms, isEmpty);
      }
    });

    test('a store failure is returned as it came', () async {
      final h = _harness();
      h.store.failWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: principalUser(userId: _creator),
        groupId: const GroupId(_groupId),
        name: 'Friday Duel',
        size: 10,
      );
      expect((result as Err<FriendDuel>).error.kind, ErrorKind.transient);
    });
  });
}
