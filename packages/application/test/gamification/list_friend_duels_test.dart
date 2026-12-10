import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _groupId = '11111111-1111-1111-1111-111111111111';
const _otherGroupId = '22222222-2222-2222-2222-222222222222';
const _membershipId = '55555555-5555-5555-5555-555555555555';
const _viewer = 'aaaaaaaa-0000-0000-0000-000000000001';
const _stranger = 'aaaaaaaa-0000-0000-0000-000000000002';
const _owner = '00000000-0000-4000-8341-0000000000aa';

String _roomId(int n) =>
    '33333333-3333-3333-3333-${n.toString().padLeft(12, '0')}';

String _person(int n) =>
    'bbbbbbbb-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuel _ok(Result<FriendDuel> result) => (result as Ok<FriendDuel>).value;

FriendDuel _inStatus(FriendDuel room, FriendDuelStatus status) {
  switch (status) {
    case FriendDuelStatus.gathering:
      return room;
    case FriendDuelStatus.awaitingApproval:
      return _ok(room.markFull());
    case FriendDuelStatus.running:
      return _ok(
        _ok(
          room.markFull(),
        ).approve(by: const UserId(_owner), at: DateTime.utc(2026, 7, 5)),
      );
    case FriendDuelStatus.finalMatch:
      return _ok(_inStatus(room, FriendDuelStatus.running).startFinal());
    case FriendDuelStatus.finished:
      return _ok(_inStatus(room, FriendDuelStatus.finalMatch).finish());
    case FriendDuelStatus.cancelled:
      return _ok(room.cancel());
    case FriendDuelStatus.rejected:
      return _ok(_ok(room.markFull()).reject());
  }
}

FriendDuel _created({
  required int n,
  required String name,
  required DateTime createdAt,
  String group = _groupId,
}) => _ok(
  FriendDuel.create(
    id: FriendDuelId(_roomId(n)),
    groupId: GroupId(group),
    creatorId: UserId(_person(n)),
    name: name,
    size: 10,
    createdAt: createdAt,
  ),
);

FriendDuel _room({
  required int n,
  required String name,
  required DateTime createdAt,
  String group = _groupId,
  FriendDuelStatus status = FriendDuelStatus.gathering,
}) => _inStatus(
  _created(n: n, name: name, createdAt: createdAt, group: group),
  status,
);

/// The players of room [n]: its creator, then the viewer when [withViewer],
/// then fillers up to [count].
List<String> _seated(int n, int count, {bool withViewer = false}) {
  final seated = <String>[_person(n), if (withViewer) _viewer];
  for (var i = 0; seated.length < count; i++) {
    seated.add(
      'cccccccc-0000-0000-0000-${(n * 100 + i).toString().padLeft(12, '0')}',
    );
  }
  return seated;
}

/// A group whose only member is the viewer. Its store holds nine rooms of
/// that group and one of another, newest first by creation: suspended
/// (July 11), gathering with the viewer seated (10), waiting for the owner
/// (9), running (8), in the final (7), finished (6), cancelled (5), rejected
/// (4) and deleted (3). The room of the other group is the newest of all
/// (July 12).
({
  ListFriendDuels useCase,
  InMemoryFriendDuelStore store,
  InMemoryGroupRepository groups,
})
_harness({bool withRooms = true}) {
  final groups = InMemoryGroupRepository();
  final membership = GroupMembership.join(
    id: const GroupMembershipId(_membershipId),
    groupId: const GroupId(_groupId),
    userId: const UserId(_viewer),
    joinedAt: DateTime.utc(2026, 7, 1),
  );
  groups.seedMembership((membership as Ok<GroupMembership>).value);
  final store = InMemoryFriendDuelStore();
  if (withRooms) {
    final rooms = <FriendDuel>[
      _ok(
        _room(
          n: 1,
          name: 'Suspended Duel',
          createdAt: DateTime.utc(2026, 7, 11),
          status: FriendDuelStatus.running,
        ).suspend(DateTime.utc(2026, 7, 12)),
      ),
      _room(n: 2, name: 'Gathering Duel', createdAt: DateTime.utc(2026, 7, 10)),
      _room(
        n: 3,
        name: 'Full Duel',
        createdAt: DateTime.utc(2026, 7, 9),
        status: FriendDuelStatus.awaitingApproval,
      ),
      _room(
        n: 4,
        name: 'Running Duel',
        createdAt: DateTime.utc(2026, 7, 8),
        status: FriendDuelStatus.running,
      ),
      _room(
        n: 5,
        name: 'Final Duel',
        createdAt: DateTime.utc(2026, 7, 7),
        status: FriendDuelStatus.finalMatch,
      ),
      _room(
        n: 6,
        name: 'Finished Duel',
        createdAt: DateTime.utc(2026, 7, 6),
        status: FriendDuelStatus.finished,
      ),
      _room(
        n: 7,
        name: 'Cancelled Duel',
        createdAt: DateTime.utc(2026, 7, 5),
        status: FriendDuelStatus.cancelled,
      ),
      _room(
        n: 8,
        name: 'Rejected Duel',
        createdAt: DateTime.utc(2026, 7, 4),
        status: FriendDuelStatus.rejected,
      ),
      _ok(
        _created(
          n: 9,
          name: 'Deleted Duel',
          createdAt: DateTime.utc(2026, 7, 3),
        ).delete(DateTime.utc(2026, 7, 6)),
      ),
      _room(
        n: 10,
        name: 'Other Group Duel',
        createdAt: DateTime.utc(2026, 7, 12),
        group: _otherGroupId,
      ),
    ];
    store.rooms.addAll(rooms);
    for (final room in rooms) {
      final n = rooms.indexOf(room) + 1;
      store.players[room.id.value] = switch (n) {
        2 => _seated(n, 3, withViewer: true),
        1 || 10 => _seated(n, 4),
        _ => _seated(n, 10),
      };
    }
  }
  final useCase = ListFriendDuels(groups: groups, store: store);
  return (useCase: useCase, store: store, groups: groups);
}

List<String> _names(Result<List<FriendDuelListing>> result) => <String>[
  for (final entry in (result as Ok<List<FriendDuelListing>>).value)
    entry.duel.name,
];

void main() {
  group('ListFriendDuels', () {
    test('a member lists the rooms of the group, newest first', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _viewer),
        groupId: _groupId,
      );
      expect(_names(result), <String>[
        'Suspended Duel',
        'Gathering Duel',
        'Full Duel',
        'Running Duel',
        'Final Duel',
        'Finished Duel',
      ]);
    });

    test('deleted, cancelled and rejected rooms are hidden', () async {
      final h = _harness();
      final names = _names(
        await h.useCase.call(
          principal: principalUser(userId: _viewer),
          groupId: _groupId,
        ),
      );
      expect(names, isNot(contains('Deleted Duel')));
      expect(names, isNot(contains('Cancelled Duel')));
      expect(names, isNot(contains('Rejected Duel')));
      expect(h.store.rooms, hasLength(10));
    });

    test('the room of another group is not listed', () async {
      final h = _harness();
      final names = _names(
        await h.useCase.call(
          principal: principalUser(userId: _viewer),
          groupId: _groupId,
        ),
      );
      expect(names, isNot(contains('Other Group Duel')));
    });

    test('a suspended room is listed and says so', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _viewer),
        groupId: _groupId,
      );
      final listed = (result as Ok<List<FriendDuelListing>>).value;
      expect(listed.first.duel.name, 'Suspended Duel');
      expect(listed.first.duel.isSuspended, isTrue);
      expect(listed[1].duel.isSuspended, isFalse);
    });

    test('each room carries its player count and the viewer seat', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _viewer),
        groupId: _groupId,
      );
      final listed = (result as Ok<List<FriendDuelListing>>).value;
      final gathering = listed.firstWhere(
        (entry) => entry.duel.name == 'Gathering Duel',
      );
      expect(gathering.memberCount, 3);
      expect(gathering.viewerSeated, isTrue);
      final full = listed.firstWhere((entry) => entry.duel.name == 'Full Duel');
      expect(full.memberCount, 10);
      expect(full.viewerSeated, isFalse);
    });

    test('a group with no rooms lists none', () async {
      final h = _harness(withRooms: false);
      final result = await h.useCase.call(
        principal: principalUser(userId: _viewer),
        groupId: _groupId,
      );
      expect((result as Ok<List<FriendDuelListing>>).value, isEmpty);
    });

    test('a user who is not in the group is refused', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _stranger),
        groupId: _groupId,
      );
      final error = (result as Err<List<FriendDuelListing>>).error;
      expect(error.code, 'group.not_a_member');
      expect(error.kind, ErrorKind.authorization);
    });

    test('a player who left the group no longer sees its list', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _person(2)),
        groupId: _groupId,
      );
      expect(
        (result as Err<List<FriendDuelListing>>).error.code,
        'group.not_a_member',
      );
    });

    test('a stranger is refused before any room is read', () async {
      final h = _harness();
      h.store.failFindWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: principalUser(userId: _stranger),
        groupId: _groupId,
      );
      expect(
        (result as Err<List<FriendDuelListing>>).error.kind,
        ErrorKind.authorization,
      );
    });

    test('a malformed group id is refused', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _viewer),
        groupId: 'not-a-uuid',
      );
      final error = (result as Err<List<FriendDuelListing>>).error;
      expect(error.code, 'group.group_id_malformed');
      expect(error.kind, ErrorKind.validation);
    });

    test('a failed membership read is returned', () async {
      final h = _harness();
      h.groups.failNextWith(
        const AppError.transient('db.down', 'Database unreachable'),
      );
      final result = await h.useCase.call(
        principal: principalUser(userId: _viewer),
        groupId: _groupId,
      );
      expect(
        (result as Err<List<FriendDuelListing>>).error.kind,
        ErrorKind.transient,
      );
    });

    test('a failed read of the rooms is returned as it came', () async {
      final h = _harness();
      h.store.failFindWith = const AppError.transient('db.down', 'Down');
      final result = await h.useCase.call(
        principal: principalUser(userId: _viewer),
        groupId: _groupId,
      );
      expect(
        (result as Err<List<FriendDuelListing>>).error.kind,
        ErrorKind.transient,
      );
    });
  });
}
