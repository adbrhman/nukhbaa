import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/index.dart' as duels_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _finishedId = '13131313-1313-1313-1313-131313131313';
const _cancelledId = '14141414-1414-1414-1414-141414141414';
const _busyUserId = '15151515-1515-1515-1515-151515151515';

/// Only the two reads and writes these routes reach.
final class _Store implements FriendDuelStore {
  final List<FriendDuelListing> rooms = <FriendDuelListing>[];
  final List<FriendDuel> created = <FriendDuel>[];
  AppError? refusal;

  @override
  Future<Result<void>> createWithCreator(FriendDuel duel) async {
    final AppError? error = refusal;
    if (error != null) return Result.err(error);
    created.add(duel);
    return const Result.ok(null);
  }

  @override
  Future<Result<List<FriendDuelListing>>> listByGroup({
    required GroupId groupId,
    required UserId viewer,
  }) async => Result.ok(rooms);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  final List<List<UserId>> asked = <List<UserId>>[];
  AppError? failure;

  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async {
    asked.add(userIds);
    final AppError? error = failure;
    if (error != null) return Result.err(error);
    // Not const: a UserId overrides ==, so it cannot key a const map.
    return Result.ok(<UserId, WeeklyLeagueMemberProfile>{
      const UserId(kOwnerUserId): const WeeklyLeagueMemberProfile(
        displayName: 'Owner',
      ),
      const UserId(kMemberUserId): const WeeklyLeagueMemberProfile(
        displayName: 'Member',
      ),
    });
  }
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

FriendDuel _room(
  String id, {
  FriendDuelStatus status = FriendDuelStatus.gathering,
}) => FriendDuel.fromStored(
  id: (FriendDuelId.tryParse(id) as Ok<FriendDuelId>).value,
  groupId: const GroupId(kGroupId),
  creatorId: const UserId(kOwnerUserId),
  name: 'Room',
  size: 10,
  status: status,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: null,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 10),
);

// NKfdl17c
/// GET and POST `/groups/{id}/duels` through the real use-cases.
void main() {
  late _Store store;
  late _Profiles profiles;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store();
    profiles = _Profiles();
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      )
      ..seedMembership(
        storedMembership(id: kOwnerMembershipId, userId: _busyUserId),
      );
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        listFriendDuels: ListFriendDuels(groups: groups, store: store),
        createFriendDuel: CreateFriendDuel(
          groups: groups,
          store: store,
          idGenerator: ScriptedIdGenerator([_duelId]),
          clock: FixedClock(DateTime.utc(2026, 12, 12)),
        ),
        friendDuelProfiles: profiles,
        ownerSwitches: switches,
      );

  Future<Response> get({
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
  }) => duels_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      method: HttpMethod.get,
    ),
    kGroupId,
  );

  Future<Response> post(
    Object? body, {
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
  }) => duels_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      body: body,
    ),
    groupId,
  );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  group('GET', () {
    test('lists the shown rooms and names them in one read', () async {
      store.rooms.addAll([
        FriendDuelListing(
          duel: _room(_duelId),
          memberCount: 3,
          viewerSeated: true,
        ),
        FriendDuelListing(
          duel: _room(_finishedId, status: FriendDuelStatus.finished),
          memberCount: 10,
          viewerSeated: false,
          championId: const UserId(kMemberUserId),
        ),
        FriendDuelListing(
          duel: _room(_cancelledId, status: FriendDuelStatus.cancelled),
          memberCount: 1,
          viewerSeated: false,
        ),
      ]);

      final response = await get();

      expect(response.statusCode, HttpStatus.ok);
      final rooms = ((await decodeBody(response))['duels']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(rooms.map((r) => r['id']), [_duelId, _finishedId]);
      expect(rooms.first['creator_name'], 'Owner');
      expect(rooms.first['member_count'], 3);
      expect(rooms.first['is_member'], isTrue);
      expect(rooms.first.containsKey('champion_user_id'), isFalse);
      expect(rooms.last['champion_user_id'], kMemberUserId);
      expect(rooms.last['champion_name'], 'Member');
      expect(profiles.asked, hasLength(1));
      expect(profiles.asked.single, [
        const UserId(kOwnerUserId),
        const UserId(kMemberUserId),
      ]);
    });

    test('a group with no room reads no profile', () async {
      final response = await get();

      expect(response.statusCode, HttpStatus.ok);
      expect((await decodeBody(response))['duels'], isEmpty);
      expect(profiles.asked, isEmpty);
    });

    test('a non-member is refused', () async {
      final response = await get(principal: nonMemberPrincipal());

      expect(response.statusCode, HttpStatus.unauthorized);
      expect(await codeOf(response), 'group.not_a_member');
    });

    test('a failed name read is answered as it is', () async {
      store.rooms.add(
        FriendDuelListing(
          duel: _room(_duelId),
          memberCount: 1,
          viewerSeated: false,
        ),
      );
      profiles.failure = const AppError.transient('db.down', 'down');

      final response = await get();

      expect(response.statusCode, HttpStatus.serviceUnavailable);
    });
  });

  group('POST', () {
    test('opens a room for the principal and returns it', () async {
      final response = await post({'name': '  Cup  ', 'size': 10});

      expect(response.statusCode, HttpStatus.ok);
      final room = await decodeBody(response);
      expect(room['id'], _duelId);
      expect(room['name'], 'Cup');
      expect(room['status'], 'gathering');
      expect(room['member_count'], 1);
      expect(room['is_member'], isTrue);
      expect(room['creator_id'], kMemberUserId);
      expect(room['creator_name'], 'Member');
      expect(store.created.single.creatorId, const UserId(kMemberUserId));
    });

    test('a failed name read after the write still answers 200', () async {
      profiles.failure = const AppError.transient('db.down', 'down');

      final response = await post({'name': 'Cup', 'size': 10});

      expect(response.statusCode, HttpStatus.ok);
      expect((await decodeBody(response))['creator_name'], '');
      expect(store.created, hasLength(1));
    });

    test('a bad body or group id stores nothing', () async {
      final noSize = await post({'name': 'Cup'});
      final oddSize = await post({'name': 'Cup', 'size': 11});
      final badGroup = await post({'name': 'Cup', 'size': 10}, groupId: 'x');

      expect(await codeOf(noSize), 'request.field_missing');
      expect(await codeOf(oddSize), 'friend_duel.invalid_size');
      expect(await codeOf(badGroup), 'group.group_id_malformed');
      expect(store.created, isEmpty);
    });

    test('a non-member is refused', () async {
      final response = await post({
        'name': 'Cup',
        'size': 10,
      }, principal: nonMemberPrincipal());

      expect(response.statusCode, HttpStatus.unauthorized);
      expect(await codeOf(response), 'friend_duel.not_group_member');
      expect(store.created, isEmpty);
    });

    test('a second open room is a conflict', () async {
      store.refusal = const AppError.invariant(
        'friend_duel.creator_has_open_room',
        'one open room',
      );

      final response = await post({'name': 'Cup', 'size': 10});

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.creator_has_open_room');
    });

    test('the eleventh attempt in an hour is held back', () async {
      const busy = AuthenticatedUser(
        userId: UserId(_busyUserId),
        role: PlatformRole.user,
      );
      for (var i = 0; i < 10; i++) {
        final ok = await post({'name': 'Cup', 'size': 10}, principal: busy);
        expect(ok.statusCode, HttpStatus.ok);
      }

      final held = await post({'name': 'Cup', 'size': 10}, principal: busy);

      expect(held.statusCode, HttpStatus.tooManyRequests);
      expect(store.created, hasLength(10));
    });
  });

  test('the switch off refuses the read and the write', () async {
    final read = await get(switches: const _Closed());
    final write = await post({
      'name': 'Cup',
      'size': 10,
    }, switches: const _Closed());

    expect(read.statusCode, HttpStatus.conflict);
    expect(await codeOf(read), 'friend_duels.paused');
    expect(write.statusCode, HttpStatus.conflict);
    expect(store.created, isEmpty);
  });

  test('a root without the rooms answers 503', () async {
    final response = await duels_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(),
        principal: memberPrincipal(),
        method: HttpMethod.get,
      ),
      kGroupId,
    );

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect(await codeOf(response), 'friend_duels.unavailable');
  });

  test('only GET and POST are served', () async {
    final response = await duels_route.onRequest(
      wireContext(
        root: rootWith(),
        principal: memberPrincipal(),
        method: HttpMethod.delete,
      ),
      kGroupId,
    );

    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}
