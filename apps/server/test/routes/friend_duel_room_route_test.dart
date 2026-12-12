import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/index.dart' as page_route;
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/join.dart' as join_route;
import 'competition_route_harness.dart';

const _duelId = '12121212-1212-1212-1212-121212121212';
const _otherGroupId = '77777777-7777-7777-7777-777777777777';

/// Only the reads and the seat these routes reach.
final class _Store implements FriendDuelStore {
  FriendDuel? room;
  final List<UserId> players = <UserId>[];
  final List<UserId> seated = <UserId>[];
  AppError? refusal;

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      Result.ok(List<UserId>.of(players));

  @override
  Future<Result<FriendDuel>> addPlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) async {
    final AppError? error = refusal;
    if (error != null) return Result.err(error);
    players.add(userId);
    seated.add(userId);
    return Result.ok(room!);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// A room that is not approved never reaches the sheet.
final class _Sheets implements FriendDuelSheetReader {
  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  AppError? failure;

  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async {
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

final class _Owners implements OwnerNotices {
  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

FriendDuel _room({
  FriendDuelStatus status = FriendDuelStatus.gathering,
  DateTime? suspendedAt,
}) => FriendDuel.fromStored(
  id: (FriendDuelId.tryParse(_duelId) as Ok<FriendDuelId>).value,
  groupId: const GroupId(kGroupId),
  creatorId: const UserId(kOwnerUserId),
  name: 'Room',
  size: 10,
  status: status,
  approvedBy: null,
  approvedAt: null,
  suspendedAt: suspendedAt,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 10),
);

// NKfdl18
/// GET `/groups/{id}/duels/{duelId}` and POST `.../join` through the real
/// use-cases.
void main() {
  late _Store store;
  late _Profiles profiles;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store()
      ..room = _room()
      ..players.add(const UserId(kOwnerUserId));
    profiles = _Profiles();
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) =>
      CompositionRoot.forTesting(
        getFriendDuel: GetFriendDuel(
          store: store,
          sheets: _Sheets(),
          groups: groups,
          profiles: profiles,
          clock: FixedClock(DateTime.utc(2026, 12, 12)),
        ),
        joinFriendDuel: JoinFriendDuel(
          groups: groups,
          store: store,
          clock: FixedClock(DateTime.utc(2026, 12, 12)),
          owners: _Owners(),
        ),
        ownerSwitches: switches,
      );

  Future<Response> read({
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    String duelId = _duelId,
    HttpMethod method = HttpMethod.get,
  }) => page_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      method: method,
    ),
    groupId,
    duelId,
  );

  Future<Response> join({
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    String duelId = _duelId,
    HttpMethod method = HttpMethod.post,
  }) => join_route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      method: method,
    ),
    groupId,
    duelId,
  );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  group('GET page', () {
    test('a member of the group reads a gathering room', () async {
      final response = await read();

      expect(response.statusCode, HttpStatus.ok);
      final page = await decodeBody(response);
      final duel = page['duel']! as Map<String, Object?>;
      expect(duel['id'], _duelId);
      expect(duel['status'], 'gathering');
      expect(duel['member_count'], 1);
      expect(duel['is_member'], isFalse);
      expect(duel['creator_name'], 'Owner');
      final members = (page['members']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(members.single['user_id'], kOwnerUserId);
      expect(members.single['is_creator'], isTrue);
      expect(page['rounds'], isEmpty);
      expect(page['standings'], isEmpty);
      expect(page.containsKey('final'), isFalse);
    });

    test('a player of the room reads it as a member', () async {
      store.players.add(const UserId(kMemberUserId));

      final page = await decodeBody(await read());

      final duel = page['duel']! as Map<String, Object?>;
      expect(duel['is_member'], isTrue);
      expect(duel['member_count'], 2);
    });

    test('a missing room is not found', () async {
      store.room = null;

      final response = await read();

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_found');
    });

    test('someone outside the group is told it is not found', () async {
      final response = await read(principal: nonMemberPrincipal());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_found');
    });

    test('the room of another group in the path is not found', () async {
      final response = await read(groupId: _otherGroupId);

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_found');
    });

    test('a malformed room id is a bad request', () async {
      final response = await read(duelId: 'x');

      expect(response.statusCode, HttpStatus.badRequest);
    });

    test('a failed name read is answered as it is', () async {
      profiles.failure = const AppError.transient('db.down', 'down');

      final response = await read();

      expect(response.statusCode, HttpStatus.serviceUnavailable);
    });

    test('the switch off refuses the read', () async {
      final response = await read(switches: const _Closed());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duels.paused');
    });

    test('a root without the rooms answers 503', () async {
      final response = await page_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: memberPrincipal(),
          method: HttpMethod.get,
        ),
        kGroupId,
        _duelId,
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect(await codeOf(response), 'friend_duels.unavailable');
    });

    test('only GET is served', () async {
      final response = await read(method: HttpMethod.post);

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });
  });

  group('POST join', () {
    test('seats the principal and returns the room page', () async {
      final response = await join();

      expect(response.statusCode, HttpStatus.ok);
      expect(store.seated, [const UserId(kMemberUserId)]);
      final page = await decodeBody(response);
      final duel = page['duel']! as Map<String, Object?>;
      expect(duel['id'], _duelId);
      expect(duel['is_member'], isTrue);
      expect(duel['member_count'], 2);
      final members = (page['members']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(members.map((m) => m['user_id']), [kOwnerUserId, kMemberUserId]);
    });

    test('someone outside the group cannot take a seat', () async {
      final response = await join(principal: nonMemberPrincipal());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_found');
      expect(store.seated, isEmpty);
    });

    test('a missing room is not found', () async {
      store.room = null;

      final response = await join();

      expect(await codeOf(response), 'friend_duel.not_found');
      expect(store.seated, isEmpty);
    });

    test('a room that is not gathering takes nobody', () async {
      store.room = _room(status: FriendDuelStatus.running);

      final response = await join();

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.not_gathering');
      expect(store.seated, isEmpty);
    });

    test('a suspended room takes nobody', () async {
      store.room = _room(suspendedAt: DateTime.utc(2026, 12, 11));

      final response = await join();

      expect(await codeOf(response), 'friend_duel.suspended');
      expect(store.seated, isEmpty);
    });

    test('a player already seated is a conflict', () async {
      store.refusal = const AppError.invariant(
        'friend_duel.already_member',
        'already seated',
      );

      final response = await join();

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duel.already_member');
    });

    test('a failed read after the seat is answered, the seat stays', () async {
      profiles.failure = const AppError.transient('db.down', 'down');

      final response = await join();

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect(store.seated, [const UserId(kMemberUserId)]);
    });

    test('a malformed group id seats nobody', () async {
      final response = await join(groupId: 'x');

      expect(await codeOf(response), 'group.group_id_malformed');
      expect(store.seated, isEmpty);
    });

    test('the switch off refuses the seat', () async {
      final response = await join(switches: const _Closed());

      expect(response.statusCode, HttpStatus.conflict);
      expect(await codeOf(response), 'friend_duels.paused');
      expect(store.seated, isEmpty);
    });

    test('a root without the rooms answers 503', () async {
      final response = await join_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(),
          principal: memberPrincipal(),
        ),
        kGroupId,
        _duelId,
      );

      expect(response.statusCode, HttpStatus.serviceUnavailable);
      expect(await codeOf(response), 'friend_duels.unavailable');
    });

    test('only POST is served', () async {
      final response = await join(method: HttpMethod.get);

      expect(response.statusCode, HttpStatus.methodNotAllowed);
      expect(store.seated, isEmpty);
    });
  });
}
