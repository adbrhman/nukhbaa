import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart';

// NKsqd10c
const _owner = 'aaaaaaaa-0000-0000-0000-000000000001';
const _member = 'bbbbbbbb-0000-0000-0000-000000000002';
const _outsider = 'cccccccc-0000-0000-0000-000000000003';
const _groupId = '11111111-1111-1111-1111-111111111111';

final DateTime _now = DateTime.utc(2026, 12, 16, 9);
final DateTime _before = DateTime.utc(2026, 12, 1, 9);

Group _group({
  GroupSystem system = GroupSystem.monthly,
  DateTime? duelsSince,
}) => Group.fromStored(
  id: const GroupId(_groupId),
  ownerId: const UserId(_owner),
  name: 'The Circle',
  inviteCode: (InviteCode.tryParse(sampleCode) as Ok<InviteCode>).value,
  createdAt: DateTime.utc(2026, 7, 1),
  system: system,
  duelsSince: duelsSince,
);

/// A group of [members] people: the owner, [_member] and the rest.
InMemoryGroupRepository _repo({
  int members = 6,
  GroupSystem system = GroupSystem.monthly,
  DateTime? duelsSince,
}) {
  final repo = InMemoryGroupRepository()
    ..seedGroup(_group(system: system, duelsSince: duelsSince))
    ..seedMembership(
      storedMembership(
        id: '22222222-2222-2222-2222-222222222201',
        groupId: _groupId,
        userId: _owner,
        role: GroupRole.owner,
        joinedAt: DateTime.utc(2026, 7, 1),
      ),
    );
  for (var i = 2; i <= members; i++) {
    repo.seedMembership(
      storedMembership(
        id: '22222222-2222-2222-2222-2222222222${i.toString().padLeft(2, '0')}',
        groupId: _groupId,
        userId: i == 2
            ? _member
            : 'dddddddd-0000-0000-0000-${i.toString().padLeft(12, '0')}',
        joinedAt: DateTime.utc(2026, 7, i),
      ),
    );
  }
  return repo;
}

ChangeGroupSystem _useCase(InMemoryGroupRepository repo) =>
    ChangeGroupSystem(repository: repo, clock: FakeClock(_now));

Future<Group> _stored(InMemoryGroupRepository repo) async =>
    ((await repo.findGroup(const GroupId(_groupId))) as Ok<Group?>).value!;

void main() {
  group('ChangeGroupSystem — owner-only', () {
    test('the owner moves a group to duels and the moment is kept', () async {
      final repo = _repo();
      final result = await _useCase(repo).call(
        principal: principalUser(userId: _owner),
        groupId: _groupId,
        system: 'duels',
      );
      final changed = (result as Ok<Group>).value;
      expect(changed.system, GroupSystem.duels);
      expect(changed.duelsSince, _now);
      final stored = await _stored(repo);
      expect(stored.system, GroupSystem.duels);
      expect(stored.duelsSince, _now);
    });

    test('a move between the point systems keeps no start date', () async {
      final repo = _repo(members: 2);
      final result = await _useCase(repo).call(
        principal: principalUser(userId: _owner),
        groupId: _groupId,
        system: 'weekly',
      );
      final changed = (result as Ok<Group>).value;
      expect(changed.system, GroupSystem.weekly);
      expect(changed.duelsSince, isNull);
      expect((await _stored(repo)).system, GroupSystem.weekly);
    });

    test('a plain member is refused group.not_owner', () async {
      final repo = _repo();
      final result = await _useCase(repo).call(
        principal: principalUser(userId: _member),
        groupId: _groupId,
        system: 'duels',
      );
      final error = (result as Err<Group>).error;
      expect(error.code, 'group.not_owner');
      expect(error.kind, ErrorKind.authorization);
      expect((await _stored(repo)).system, GroupSystem.monthly);
    });

    test('a non-member is refused group.not_a_member', () async {
      final result = await _useCase(_repo()).call(
        principal: principalUser(userId: _outsider),
        groupId: _groupId,
        system: 'duels',
      );
      expect((result as Err<Group>).error.code, 'group.not_a_member');
    });
  });

  group('ChangeGroupSystem — the rules', () {
    test('duels needs six members and changes nothing below that', () async {
      final repo = _repo(members: 5);
      final result = await _useCase(repo).call(
        principal: principalUser(userId: _owner),
        groupId: _groupId,
        system: 'duels',
      );
      final error = (result as Err<Group>).error;
      expect(error.code, 'group.duels_needs_six');
      expect(error.kind, ErrorKind.invariant);
      final stored = await _stored(repo);
      expect(stored.system, GroupSystem.monthly);
      expect(stored.duelsSince, isNull);
    });

    test('a duels group cannot leave duels', () async {
      final repo = _repo(system: GroupSystem.duels, duelsSince: _before);
      final result = await _useCase(repo).call(
        principal: principalUser(userId: _owner),
        groupId: _groupId,
        system: 'monthly',
      );
      expect((result as Err<Group>).error.code, 'group.system_locked');
      final stored = await _stored(repo);
      expect(stored.system, GroupSystem.duels);
      expect(stored.duelsSince, _before);
    });

    test('choosing duels again keeps the first start date', () async {
      final repo = _repo(system: GroupSystem.duels, duelsSince: _before);
      final result = await _useCase(repo).call(
        principal: principalUser(userId: _owner),
        groupId: _groupId,
        system: 'duels',
      );
      expect((result as Ok<Group>).value.duelsSince, _before);
      expect((await _stored(repo)).duelsSince, _before);
    });

    test('an unknown system is a validation error', () async {
      final result = await _useCase(_repo()).call(
        principal: principalUser(userId: _owner),
        groupId: _groupId,
        system: 'knockout',
      );
      final error = (result as Err<Group>).error;
      expect(error.code, 'group.system_unknown');
      expect(error.kind, ErrorKind.validation);
    });

    test('a malformed group id is a validation error', () async {
      final result = await _useCase(_repo()).call(
        principal: principalUser(userId: _owner),
        groupId: 'not-a-uuid',
        system: 'duels',
      );
      expect((result as Err<Group>).error.kind, ErrorKind.validation);
    });

    test('a storage failure is returned and nothing changes', () async {
      final repo = _repo();
      final useCase = _useCase(repo);
      repo.failNextWith(
        const AppError.transient('store.down', 'The store is down'),
      );
      final result = await useCase.call(
        principal: principalUser(userId: _owner),
        groupId: _groupId,
        system: 'duels',
      );
      expect((result as Err<Group>).error.kind, ErrorKind.transient);
      expect((await _stored(repo)).system, GroupSystem.monthly);
    });
  });
}
