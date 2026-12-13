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

/// Only the write this route reaches (and the read its root requires).
final class _Store implements FriendDuelStore {
  final List<FriendDuel> created = <FriendDuel>[];

  @override
  Future<Result<void>> createWithCreator(FriendDuel duel) async {
    created.add(duel);
    return const Result.ok(null);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async {
    // Not const: a UserId overrides ==, so it cannot key a const map.
    return Result.ok(<UserId, WeeklyLeagueMemberProfile>{
      const UserId(kMemberUserId): const WeeklyLeagueMemberProfile(
        displayName: 'Member',
      ),
    });
  }
}

// NKtmd09b
/// POST `/groups/{id}/duels` with a team room, through the real use-case.
///
/// The create limit is per process and per player (10 an hour), and the
/// member of the group below hits it nine times here: add a test that posts
/// as the member only after counting.
void main() {
  late _Store store;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store();
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
  });

  CompositionRoot rootWith() => CompositionRoot.forTesting(
    listFriendDuels: ListFriendDuels(groups: groups, store: store),
    createFriendDuel: CreateFriendDuel(
      groups: groups,
      store: store,
      idGenerator: ScriptedIdGenerator([_duelId]),
      clock: FixedClock(DateTime.utc(2026, 12, 13)),
    ),
    friendDuelProfiles: _Profiles(),
  );

  Future<Response> post(Object? body, {AuthenticatedUser? principal}) =>
      duels_route.onRequest(
        wireContext(
          root: rootWith(),
          principal: principal ?? memberPrincipal(),
          body: body,
        ),
        kGroupId,
      );

  Future<Object?> codeOf(Response response) async =>
      (await decodeBody(response))['code'];

  test(
    'opens a team room and seats nobody: the organizer sits later',
    () async {
      final response = await post({
        'name': '  Cup  ',
        'size': 40,
        'mode': 'teams',
        'team_size': 10,
      });

      expect(response.statusCode, HttpStatus.ok);
      final room = await decodeBody(response);
      expect(room['id'], _duelId);
      expect(room['name'], 'Cup');
      expect(room['status'], 'gathering');
      expect(room['mode'], 'teams');
      expect(room['team_size'], 10);
      expect(room['size'], 40);
      expect(room['member_count'], 0);
      expect(room['is_member'], isFalse);
      expect(room['creator_id'], kMemberUserId);
      expect(room['creator_name'], 'Member');
      final stored = store.created.single;
      expect(stored.mode, FriendDuelMode.teams);
      expect(stored.teamSize, 10);
      expect(stored.size, 40);
      expect(stored.creatorId, const UserId(kMemberUserId));
    },
  );

  test(
    'an explicit or null mode is an individual room with its creator',
    () async {
      final named = await post({
        'name': 'Cup',
        'size': 10,
        'mode': 'individual',
        'team_size': null,
      });
      final unnamed = await post({'name': 'Cup', 'size': 10, 'mode': null});

      for (final response in [named, unnamed]) {
        expect(response.statusCode, HttpStatus.ok);
        final room = await decodeBody(response);
        expect(room['mode'], 'individual');
        expect(room.containsKey('team_size'), isFalse);
        expect(room['member_count'], 1);
        expect(room['is_member'], isTrue);
      }
      expect(store.created, hasLength(2));
      expect(
        store.created.map((room) => room.mode),
        everyElement(FriendDuelMode.individual),
      );
      expect(store.created.map((room) => room.teamSize), everyElement(isNull));
    },
  );

  test('a bad mode or team shape stores nothing', () async {
    final cases = <(Map<String, Object?>, String)>[
      (
        {'name': 'Cup', 'size': 40, 'mode': 'league'},
        'friend_duel.mode_unknown',
      ),
      ({'name': 'Cup', 'size': 40, 'mode': 7}, 'request.field_type'),
      (
        {'name': 'Cup', 'size': 40, 'mode': 'teams', 'team_size': '10'},
        'request.field_type',
      ),
      (
        {'name': 'Cup', 'size': 40, 'mode': 'teams'},
        'friend_duel.invalid_team_size',
      ),
      (
        {'name': 'Cup', 'size': 10, 'mode': 'individual', 'team_size': 10},
        'friend_duel.unexpected_team_size',
      ),
      (
        {'name': 'Cup', 'size': 41, 'mode': 'teams', 'team_size': 10},
        'friend_duel.invalid_team_count',
      ),
    ];

    for (final (body, code) in cases) {
      final response = await post(body);

      expect(response.statusCode, HttpStatus.badRequest, reason: '$body');
      expect(await codeOf(response), code, reason: '$body');
    }
    expect(store.created, isEmpty);
  });

  test('a non-member cannot open a team room', () async {
    final response = await post({
      'name': 'Cup',
      'size': 40,
      'mode': 'teams',
      'team_size': 10,
    }, principal: nonMemberPrincipal());

    expect(response.statusCode, HttpStatus.unauthorized);
    expect(await codeOf(response), 'friend_duel.not_group_member');
    expect(store.created, isEmpty);
  });
}
