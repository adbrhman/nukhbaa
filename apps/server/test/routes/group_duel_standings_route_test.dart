import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels-standings/index.dart' as route;
import 'competition_route_harness.dart';

/// A cycle of four: the owner beat the member, and two others drew.
GroupDuelCycleRead _cycle() => GroupDuelCycleRead(
  groupId: const GroupId(kGroupId),
  cycleNo: 2,
  startsOn: DateTime.utc(2026, 12, 8),
  roster: <UserId>[
    const UserId(kUserId),
    const UserId(kMemberUserId),
    const UserId(kOwnerUserId),
    const UserId(kNonMemberUserId),
  ],
  settledDays: 1,
  meetings: <GroupDuelMeeting>[
    const GroupDuelMeeting(
      first: UserId(kUserId),
      second: UserId(kMemberUserId),
      firstPoints: 9,
      secondPoints: 4,
      result: GroupDuelResult.firstWins,
    ),
    const GroupDuelMeeting(
      first: UserId(kOwnerUserId),
      second: UserId(kNonMemberUserId),
      firstPoints: 5,
      secondPoints: 5,
      result: GroupDuelResult.draw,
    ),
  ],
);

/// The names of the group's members, by user id.
final class _Roster implements GroupRosterStore {
  final Map<String, String> names = <String, String>{};

  @override
  Future<Result<bool>> removeMembership(GroupId groupId, UserId userId) async =>
      const Result.ok(false);

  @override
  Future<Result<bool>> deleteGroup(GroupId groupId) async =>
      const Result.ok(false);

  @override
  Future<Result<Set<String>>> memberParticipantIds(
    GroupId groupId,
    SeasonId seasonId,
  ) async => const Result.ok(<String>{});

  @override
  Future<Result<Map<String, String>>> memberDisplayNames(
    GroupId groupId,
  ) async => Result.ok(names);
}

/// `GET /groups/{id}/duels-standings` through the real wiring: a member
/// reads the cycle's standings the server counted; anyone else is refused
/// identically.
void main() {
  CompositionRoot root({bool wired = true}) {
    final groups = InMemoryGroupRepository()
      ..seedMembership(
        storedMembership(
          id: kOwnerMembershipId,
          userId: kUserId,
          role: GroupRole.owner,
        ),
      )
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
    final roster = _Roster()
      ..names[kUserId] = 'Me'
      ..names[kMemberUserId] = 'Friend';
    return CompositionRoot.forTesting(
      getGroupDuelStandings: wired
          ? GetGroupDuelStandings(
              groups: groups,
              cycles: _Cycles(),
              roster: roster,
            )
          : null,
    );
  }

  Future<Response> get(
    CompositionRoot r, {
    String? cycle,
    AuthenticatedUser? principal,
    HttpMethod method = HttpMethod.get,
  }) => route.onRequest(
    wireContext(
      root: r,
      principal: principal ?? userPrincipal(),
      method: method,
      queryParameters: cycle == null
          ? const <String, String>{}
          : <String, String>{'cycle': cycle},
    ),
    kGroupId,
  );

  test('a member reads the standings the server counted', () async {
    final response = await get(root());

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    expect(body['cycle_no'], 2);
    expect(body['starts_on'], '2026-12-08');
    expect(body['days_in_cycle'], 3);
    expect(body['settled_days'], 1);
    expect(body['is_complete'], false);
    final rows = (body['rows']! as List<Object?>).cast<Map<String, Object?>>();
    expect(rows.first['user_id'], kUserId);
    expect(rows.first['league_points'], 3);
    expect(rows.first['rank'], 1);
  });

  test('each member gets the latest duel from their own side', () async {
    final response = await get(root());

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    final rows = (body['rows']! as List<Object?>).cast<Map<String, Object?>>();
    Map<String, Object?> lastOf(String userId) =>
        (rows.singleWhere((r) => r['user_id'] == userId)['last_duel']!
                as Map<Object?, Object?>)
            .cast<String, Object?>();

    final mine = lastOf(kUserId);
    expect(mine['opponent_id'], kMemberUserId);
    expect(mine['opponent_name'], 'Friend');
    expect(mine['outcome'], 'win');
    expect(mine['own_points'], 9);
    expect(mine['opponent_points'], 4);

    final theirs = lastOf(kMemberUserId);
    expect(theirs['opponent_id'], kUserId);
    expect(theirs['opponent_name'], 'Me');
    expect(theirs['outcome'], 'loss');
    expect(theirs['own_points'], 4);
    expect(theirs['opponent_points'], 9);

    // Neither of the level pair has a name in the roster.
    final level = lastOf(kOwnerUserId);
    expect(level['opponent_id'], kNonMemberUserId);
    expect(level.containsKey('opponent_name'), isFalse);
    expect(level['outcome'], 'draw');
  });

  test('?cycle= travels to the use case and names the cycle read', () async {
    final response = await get(root(), cycle: '2');

    expect(response.statusCode, HttpStatus.ok);
    expect((await decodeBody(response))['cycle_no'], 2);
  });

  test('a cycle that does not exist is 200 with a null body', () async {
    final response = await get(root(), cycle: '9');

    expect(response.statusCode, HttpStatus.ok);
    expect(await response.body(), 'null');
  });

  test('a cycle below 1 is a 400 with its own code', () async {
    final response = await get(root(), cycle: '0');

    expect(response.statusCode, HttpStatus.badRequest);
    expect((await decodeBody(response))['code'], 'group_duel.cycle_malformed');
  });

  test('someone outside the group is refused (401)', () async {
    final response = await get(root(), principal: nonMemberPrincipal());

    expect(response.statusCode, HttpStatus.unauthorized);
    expect((await decodeBody(response))['code'], 'group.not_a_member');
  });

  test('503 where the use case is not wired', () async {
    final response = await get(root(wired: false));

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect((await decodeBody(response))['code'], 'group_duels.unavailable');
  });

  test('any other method is 405', () async {
    final response = await get(root(), method: HttpMethod.post);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}

/// The cycle the group has played: cycle 2, and none for any other number.
final class _Cycles implements GroupDuelCycleReader {
  @override
  Future<Result<GroupDuelCycleRead?>> cycleOf({
    required GroupId groupId,
    int? cycleNo,
  }) async {
    if (groupId.value != kGroupId) {
      return const Result.err(
        AppError.transient('db.down', 'The store is down.'),
      );
    }
    return Result.ok(cycleNo == null || cycleNo == 2 ? _cycle() : null);
  }
}
