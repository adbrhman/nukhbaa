import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/index.dart' as duels_route;
import 'competition_route_harness.dart';

/// The `friend_duels` row, switched on with a share of [percent].
final class _Table implements PostgresConnection {
  _Table(this.percent);

  /// Null fails the read of the share.
  final int? percent;

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    if (!sql.contains('rollout_percent')) {
      return const Result.ok([
        {'is_on': true},
      ]);
    }
    final int? share = percent;
    if (share == null) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    return Result.ok([
      {'rollout_percent': share},
    ]);
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) => action(this);

  @override
  Future<void> close() async {}
}

final class _Store implements FriendDuelStore {
  @override
  Future<Result<List<FriendDuelListing>>> listByGroup({
    required GroupId groupId,
    required UserId viewer,
  }) async => const Result.ok(<FriendDuelListing>[]);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

// NKrdm07b
/// R08a2: the friend duel routes are open to the switch's share alone.
void main() {
  final int bucket = ownerRolloutBucket(
    key: OwnerSwitch.friendDuels.key,
    user: const UserId(kMemberUserId),
  );

  Future<Response> get(int? percent) {
    final groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
    final store = _Store();
    return duels_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(
          listFriendDuels: ListFriendDuels(groups: groups, store: store),
          createFriendDuel: CreateFriendDuel(
            groups: groups,
            store: store,
            idGenerator: ScriptedIdGenerator(const []),
            clock: FixedClock(DateTime.utc(2026, 12, 29)),
          ),
          friendDuelProfiles: _Profiles(),
          ownerSwitches: PostgresOwnerSwitches(_Table(percent)),
        ),
        principal: memberPrincipal(),
        method: HttpMethod.get,
      ),
      kGroupId,
    );
  }

  test('a player inside the share reads the rooms', () async {
    expect((await get(bucket + 1)).statusCode, HttpStatus.ok);
    expect((await get(100)).statusCode, HttpStatus.ok);
  });

  test('a player outside the share is told the rooms are closed', () async {
    final refused = await get(bucket);

    expect(refused.statusCode, HttpStatus.conflict);
    expect((await decodeBody(refused))['code'], 'friend_duels.paused');
  });

  test('a share that cannot be read is not served', () async {
    expect((await get(null)).statusCode, HttpStatus.serviceUnavailable);
  });
}
