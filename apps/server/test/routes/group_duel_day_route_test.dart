import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels-day/[day]/index.dart' as route;
import 'competition_route_harness.dart';

const _day = '2026-12-10';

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

/// `GET /groups/{id}/duels-day/{day}` through the real wiring: a member
/// reads the written day as stored; anyone else is refused identically.
void main() {
  late _Roster roster;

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
    roster = _Roster()
      ..names[kUserId] = 'Me'
      ..names[kMemberUserId] = 'Friend';
    return CompositionRoot.forTesting(
      getGroupDuelDay: wired
          ? GetGroupDuelDay(groups: groups, days: _Days(), roster: roster)
          : null,
    );
  }

  Future<Response> get(
    CompositionRoot r,
    String day, {
    AuthenticatedUser? principal,
    HttpMethod method = HttpMethod.get,
  }) => route.onRequest(
    wireContext(
      root: r,
      principal: principal ?? userPrincipal(),
      method: method,
    ),
    kGroupId,
    day,
  );

  test('a member reads the day exactly as it was written', () async {
    final response = await get(root(), _day);

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    expect(body['day'], _day);
    expect(body['status'], 'settled');
    expect(body['cycle_no'], 2);
    expect(body['day_no'], 3);
    final duels = (body['duels']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(
      [
        for (final d in duels)
          (
            d['first'],
            d['first_name'],
            d['first_points'],
            d['second'],
            d['second_points'],
            d['result'],
          ),
      ],
      [(kUserId, 'Me', 9, kMemberUserId, 4, 'first_wins')],
    );
  });

  test('a day that was never written is 200 with a null body', () async {
    final response = await get(root(), '2026-12-09');

    expect(response.statusCode, HttpStatus.ok);
    expect(await response.body(), 'null');
  });

  test('someone outside the group is refused (401)', () async {
    final response = await get(root(), _day, principal: nonMemberPrincipal());

    expect(response.statusCode, HttpStatus.unauthorized);
    expect((await decodeBody(response))['code'], 'group.not_a_member');
  });

  test('a malformed day is a 400 with its own code', () async {
    final response = await get(root(), 'tomorrow');

    expect(response.statusCode, HttpStatus.badRequest);
    expect((await decodeBody(response))['code'], 'group_duel.day_malformed');
  });

  test('503 where the use case is not wired', () async {
    final response = await get(root(wired: false), _day);

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect((await decodeBody(response))['code'], 'group_duels.unavailable');
  });

  test('any other method is 405', () async {
    final response = await get(root(), _day, method: HttpMethod.post);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}

/// The day the group wrote: 10 December, and nothing on any other day.
final class _Days implements GroupDuelDayReader {
  @override
  Future<Result<GroupDuelDayRead?>> dayOf({
    required GroupId groupId,
    required DateTime day,
  }) async {
    if (groupId.value != kGroupId) {
      return const Result.err(
        AppError.transient('db.down', 'The store is down.'),
      );
    }
    return Result.ok(DateTime.utc(2026, 12, 10) == day ? _stored() : null);
  }
}

GroupDuelDayRead _stored() => GroupDuelDayRead(
  groupId: const GroupId(kGroupId),
  cycleNo: 2,
  rosterSize: 4,
  day: DateTime.utc(2026, 12, 10),
  status: GroupDuelDayStatus.settled,
  dayNo: 3,
  pairs: <GroupDuelDayPair>[
    GroupDuelDayPair(
      first: const UserId(kUserId),
      second: const UserId(kMemberUserId),
      firstPoints: 9,
      secondPoints: 4,
      result: GroupDuelResult.firstWins,
    ),
  ],
);
