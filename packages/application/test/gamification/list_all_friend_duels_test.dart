import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _groupA = '11111111-1111-1111-1111-111111111111';
const _groupB = '22222222-2222-2222-2222-222222222222';
const _oldId = '33333333-3333-3333-3333-333333333333';
const _newId = '44444444-4444-4444-4444-444444444444';
const _oldCreator = 'aaaaaaaa-0000-0000-0000-000000000001';
const _newCreator = 'aaaaaaaa-0000-0000-0000-000000000002';
const _owner = '00000000-0000-4000-8341-0000000000aa';
const _admin = '00000000-0000-4000-8341-0000000000bb';
const _player = '00000000-0000-4000-8341-0000000000cc';

FriendDuel _room({
  required String id,
  required String group,
  required String creator,
  required String name,
  required DateTime createdAt,
}) =>
    (FriendDuel.create(
              id: FriendDuelId(id),
              groupId: GroupId(group),
              creatorId: UserId(creator),
              name: name,
              size: 10,
              createdAt: createdAt,
            )
            as Ok<FriendDuel>)
        .value;

/// A store with two rooms, the older one first: the older in group A with
/// four players, the newer in group B with one.
({
  ListAllFriendDuels useCase,
  InMemoryFriendDuelStore store,
  FriendDuelOwnerSeats seats,
})
_harness({bool withRooms = true}) {
  final store = InMemoryFriendDuelStore();
  if (withRooms) {
    store.rooms.addAll(<FriendDuel>[
      _room(
        id: _oldId,
        group: _groupA,
        creator: _oldCreator,
        name: 'Old Duel',
        createdAt: DateTime.utc(2026, 7, 1),
      ),
      _room(
        id: _newId,
        group: _groupB,
        creator: _newCreator,
        name: 'New Duel',
        createdAt: DateTime.utc(2026, 7, 5),
      ),
    ]);
    store.players[_oldId] = <String>[_oldCreator, 'x1', 'x2', 'x3'];
    store.players[_newId] = <String>[_newCreator];
    store.groupNames[_groupA] = 'Group A';
    store.groupNames[_groupB] = 'Group B';
  }
  final seats = FriendDuelOwnerSeats(_owner);
  return (
    useCase: ListAllFriendDuels(store: store, owners: seats),
    store: store,
    seats: seats,
  );
}

AuthenticatedUser _ownerPrincipal() =>
    principalUser(userId: _owner, role: PlatformRole.admin);

void main() {
  group('ListAllFriendDuels', () {
    test('the owner sees every room, newest first', () async {
      final h = _harness();
      final result = await h.useCase.call(principal: _ownerPrincipal());
      final rooms = (result as Ok<List<FriendDuelOverview>>).value;
      expect(rooms.map((r) => r.duel.id.value), [_newId, _oldId]);
    });

    test('each room carries its group name and player count', () async {
      final h = _harness();
      final result = await h.useCase.call(principal: _ownerPrincipal());
      final rooms = (result as Ok<List<FriendDuelOverview>>).value;
      expect(rooms[0].groupName, 'Group B');
      expect(rooms[0].memberCount, 1);
      expect(rooms[1].groupName, 'Group A');
      expect(rooms[1].memberCount, 4);
    });

    test('suspended and deleted rooms are listed with their flags', () async {
      final h = _harness();
      final at = DateTime.utc(2026, 7, 9);
      h.store.rooms[0] = (h.store.rooms[0].suspend(at) as Ok<FriendDuel>).value;
      h.store.rooms[1] = (h.store.rooms[1].delete(at) as Ok<FriendDuel>).value;
      final result = await h.useCase.call(principal: _ownerPrincipal());
      final rooms = (result as Ok<List<FriendDuelOverview>>).value;
      expect(rooms, hasLength(2));
      expect(
        rooms.firstWhere((r) => r.duel.id.value == _oldId).duel.isSuspended,
        isTrue,
      );
      expect(
        rooms.firstWhere((r) => r.duel.id.value == _newId).duel.isDeleted,
        isTrue,
      );
    });

    test('no rooms is an empty list', () async {
      final h = _harness(withRooms: false);
      final result = await h.useCase.call(principal: _ownerPrincipal());
      expect((result as Ok<List<FriendDuelOverview>>).value, isEmpty);
    });

    test('an admin who is not the owner is refused', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _admin, role: PlatformRole.admin),
      );
      expect(
        (result as Err<List<FriendDuelOverview>>).error.code,
        'admin.owner_only',
      );
    });

    test('a player is refused by the role gate', () async {
      final h = _harness();
      final result = await h.useCase.call(
        principal: principalUser(userId: _player),
      );
      final error = (result as Err<List<FriendDuelOverview>>).error;
      expect(error.code, 'auth.insufficient_role');
      expect(error.kind, ErrorKind.authorization);
    });

    test('a failed seat lookup refuses, it fails closed', () async {
      final h = _harness();
      h.seats.fails = true;
      final result = await h.useCase.call(principal: _ownerPrincipal());
      expect(
        (result as Err<List<FriendDuelOverview>>).error.code,
        'admin.owner_only',
      );
    });

    test('a failed read is passed on', () async {
      final h = _harness();
      h.store.failFindWith = const AppError.transient('db.down', 'down');
      final result = await h.useCase.call(principal: _ownerPrincipal());
      expect(
        (result as Err<List<FriendDuelOverview>>).error.kind,
        ErrorKind.transient,
      );
    });
  });
}
