import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/owner/friend-duels/index.dart' as owner_duels_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _deletedId = '13131313-1313-1313-1313-131313131313';
const _finishedId = '14141414-1414-1414-1414-141414141414';
const _otherAdmin = '0c0c0c0c-0c0c-4c0c-8c0c-0c0c0c0c0c0c';

/// Only the owner's read.
final class _Store implements FriendDuelStore {
  List<FriendDuelOverview> rooms = <FriendDuelOverview>[];
  int reads = 0;

  @override
  Future<Result<List<FriendDuelOverview>>> listAll() async {
    reads++;
    return Result.ok(rooms);
  }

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
        displayName: 'Creator',
      ),
      const UserId(kMemberUserId): const WeeklyLeagueMemberProfile(
        displayName: 'Champion',
      ),
    });
  }
}

/// The owner seat is the harness admin.
final class _Seats implements OwnerNotices {
  const _Seats();

  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(kAdminId));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(user == const UserId(kAdminId));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

FriendDuelOverview _overview(
  String id, {
  FriendDuelStatus status = FriendDuelStatus.gathering,
  DateTime? suspendedAt,
  DateTime? deletedAt,
  String groupName = 'Group',
  int memberCount = 4,
  UserId? championId,
}) => FriendDuelOverview(
  duel: FriendDuel.fromStored(
    id: (FriendDuelId.tryParse(id) as Ok<FriendDuelId>).value,
    groupId: const GroupId(kGroupId),
    creatorId: const UserId(kOwnerUserId),
    name: 'Room $id',
    size: 10,
    status: status,
    approvedBy: null,
    approvedAt: null,
    suspendedAt: suspendedAt,
    deletedAt: deletedAt,
    createdAt: DateTime.utc(2026, 12, 10),
  ),
  groupName: groupName,
  memberCount: memberCount,
  championId: championId,
);

// NKfdl20b
/// GET `/owner/friend-duels` through the real use-case. The owner seat is the
/// harness admin; the owner gate itself is `/owner`'s middleware and is tested
/// with it.
void main() {
  late _Store store;
  late _Profiles profiles;

  setUp(() {
    store = _Store();
    profiles = _Profiles();
  });

  CompositionRoot rootWith({bool wired = true, OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        listAllFriendDuels: wired
            ? ListAllFriendDuels(store: store, owners: const _Seats())
            : null,
        friendDuelProfiles: wired ? profiles : null,
        ownerSwitches: switches,
      );

  Future<Response> get({
    AuthenticatedUser? principal,
    bool wired = true,
    OwnerSwitches? switches,
    HttpMethod method = HttpMethod.get,
  }) => owner_duels_route.onRequest(
    wireContext(
      root: rootWith(wired: wired, switches: switches),
      principal: principal ?? adminPrincipal(),
      method: method,
    ),
  );

  test('the owner reads every room with its group, flags and names', () async {
    store.rooms = [
      _overview(_duelId, groupName: 'First group'),
      _overview(
        _deletedId,
        status: FriendDuelStatus.awaitingApproval,
        suspendedAt: DateTime.utc(2026, 12, 11),
        deletedAt: DateTime.utc(2026, 12, 12),
        groupName: 'Second group',
        memberCount: 10,
      ),
      _overview(
        _finishedId,
        status: FriendDuelStatus.finished,
        championId: const UserId(kMemberUserId),
      ),
    ];

    final response = await get();

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    expect(body['schema_version'], 1);
    final duels = (body['duels']! as List<Object?>)
        .cast<Map<Object?, Object?>>();
    expect(duels, hasLength(3));
    expect(duels.map((d) => d['group_name']), [
      'First group',
      'Second group',
      'Group',
    ]);
    final first = (duels[0]['duel']! as Map<Object?, Object?>);
    expect(first['id'], _duelId);
    expect(first['creator_name'], 'Creator');
    expect(first['member_count'], 4);
    expect(first['is_member'], isFalse);
    expect(duels[0].containsKey('deleted_at'), isFalse);

    final second = duels[1];
    expect(second['deleted_at'], '2026-12-12T00:00:00.000Z');
    expect((second['duel']! as Map<Object?, Object?>)['suspended'], isTrue);
    expect((second['duel']! as Map<Object?, Object?>)['member_count'], 10);

    final third = (duels[2]['duel']! as Map<Object?, Object?>);
    expect(third['status'], 'finished');
    expect(third['champion_user_id'], kMemberUserId);
    expect(third['champion_name'], 'Champion');
  });

  test('one read names every creator and champion of the list', () async {
    store.rooms = [
      _overview(_duelId),
      _overview(_finishedId, championId: const UserId(kMemberUserId)),
    ];

    await get();

    expect(profiles.asked, hasLength(1));
    expect(profiles.asked.single.toSet(), {
      const UserId(kOwnerUserId),
      const UserId(kMemberUserId),
    });
  });

  test('no rooms is an empty list and no name read', () async {
    final response = await get();

    expect(response.statusCode, HttpStatus.ok);
    expect((await decodeBody(response))['duels'], isEmpty);
    expect(store.reads, 1);
    expect(profiles.asked, isEmpty);
  });

  test('the owner keeps the list while the players are paused', () async {
    store.rooms = [_overview(_duelId)];

    final response = await get(switches: const _Closed());

    expect(response.statusCode, HttpStatus.ok);
  });

  test(
    'an admin who is not the owner is refused and nothing is read',
    () async {
      final response = await get(
        principal: const AuthenticatedUser(
          userId: UserId(_otherAdmin),
          role: PlatformRole.admin,
        ),
      );

      expect(response.statusCode, HttpStatus.conflict);
      expect((await decodeBody(response))['code'], 'admin.owner_only');
      expect(store.reads, 0);
    },
  );

  test('a player is refused and nothing is read', () async {
    final response = await get(principal: userPrincipal());

    expect(response.statusCode, isNot(HttpStatus.ok));
    expect(store.reads, 0);
  });

  test('a failed name read is answered as it failed', () async {
    store.rooms = [_overview(_duelId)];
    profiles.failure = const AppError.transient(
      'profiles.down',
      'The profiles are down',
    );

    final response = await get();

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect((await decodeBody(response))['code'], 'profiles.down');
  });

  test('an unwired root answers 503', () async {
    final response = await get(wired: false);

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect((await decodeBody(response))['code'], 'friend_duels.unavailable');
  });

  test('any other method is 405', () async {
    final response = await get(method: HttpMethod.post);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
    expect(store.reads, 0);
  });
}
