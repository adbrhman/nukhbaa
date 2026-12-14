import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/week-board/[week]/index.dart' as route;
import 'competition_route_harness.dart';

const _stranger = '99999999-9999-4999-8999-999999999990';
const _pStranger = '98989898-9898-4898-8898-989898989898';
const _fixture = 'c4180000-0000-4000-8000-0000000000f1';
const _monday = '2026-11-23';

WeekPlayerTotals _line(String user, String participant, int points) =>
    (WeekPlayerTotals.of(
              userId: UserId(user),
              participantId: ParticipantId(participant),
              totalPoints: points,
              fixturesScored: 4,
              exactCount: 1,
              decidedCount: 4,
            )
            as Ok<WeekPlayerTotals>)
        .value;

/// The same fixture and the same sums for every span: the route is what is
/// under test, not the week arithmetic (the use case's own test has that).
final class _Readers implements WeekFixtureReader, WeekTotalsReader {
  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async => const Result.ok([FixtureRef(_fixture)]);

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async => Result.ok([
    _line(_stranger, _pStranger, 30),
    _line(kMemberUserId, kParticipantId2, 9),
    _line(kUserId, kParticipantId, 6),
  ]);
}

final class _Participants implements ParticipantReader {
  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) async =>
      const Result.ok(null);

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) async => Result.ok({
    for (final ParticipantId id in ids)
      id.value: id.value == kParticipantId ? 'Me' : 'Friend',
  });

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) async => const Result.ok({});
}

GroupMembership _member(String id, String user) => GroupMembership.fromStored(
  id: GroupMembershipId(id),
  groupId: const GroupId(kGroupId),
  userId: UserId(user),
  role: GroupRole.member,
  joinedAt: DateTime.utc(2026, 10),
);

/// `GET /groups/{id}/week-board/{week}` through the real wiring: a member
/// reads the week board of the group's members only; a non-member is
/// refused.
void main() {
  CompositionRoot root({bool wired = true}) {
    final groups = InMemoryGroupRepository()
      ..seedMembership(_member(kOwnerMembershipId, kUserId))
      ..seedMembership(_member(kMemberMembershipId, kMemberUserId));
    final readers = _Readers();
    return CompositionRoot.forTesting(
      getGroupWeekBoard: wired
          ? GetGroupWeekBoard(
              groups: groups,
              weekFixtureReader: readers,
              weekTotalsReader: readers,
              participantReader: _Participants(),
            )
          : null,
    );
  }

  Future<Response> get(
    CompositionRoot r,
    String week, {
    AuthenticatedUser? principal,
    HttpMethod method = HttpMethod.get,
  }) => route.onRequest(
    wireContext(
      root: r,
      principal: principal ?? userPrincipal(),
      method: method,
    ),
    kGroupId,
    week,
  );

  test('a member reads the board of the members only', () async {
    final response = await get(root(), _monday);

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    expect(body['week'], _monday);
    final entries = (body['entries']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(
      [for (final e in entries) (e['rank'], e['user_id'], e['points'])],
      [(1, kMemberUserId, 9), (2, kUserId, 6)],
    );
    expect(entries.first.containsKey('prior_points'), isFalse);
  });

  test('current names the week of now', () async {
    final response = await get(root(), 'current');

    expect(response.statusCode, HttpStatus.ok);
    expect(
      (await decodeBody(response))['week'],
      WeekWindow.containing(DateTime.now().toUtc()).key,
    );
  });

  test('someone outside the group is refused (401)', () async {
    final response = await get(
      root(),
      _monday,
      principal: nonMemberPrincipal(),
    );

    expect(response.statusCode, HttpStatus.unauthorized);
    expect((await decodeBody(response))['code'], 'group.not_a_member');
  });

  test('a bad week is a 400 with its own code', () async {
    Future<(int, Object?)> read(String week) async {
      final response = await get(root(), week);
      return (response.statusCode, (await decodeBody(response))['code']);
    }

    final String future = WeekWindow.containing(
      DateTime.now().toUtc().add(const Duration(days: 14)),
    ).key;
    expect(await read('soon'), (HttpStatus.badRequest, 'week.start_malformed'));
    expect(await read('2026-11-24'), (
      HttpStatus.badRequest,
      'week.not_monday',
    ));
    expect(await read(future), (HttpStatus.badRequest, 'week.not_started'));
  });

  test('503 where the use case is not wired', () async {
    final response = await get(root(wired: false), _monday);

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect((await decodeBody(response))['code'], 'weeks.unavailable');
  });

  test('any other method is 405', () async {
    final response = await get(root(), _monday, method: HttpMethod.post);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}
