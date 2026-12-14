import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:mocktail/mocktail.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/seasons/[seasonId]/month-board/index.dart'
    as route;
// ignore: always_use_package_imports
import '../../routes/seasons/[id]/fixture-leaderboard/index.dart'
    as season_route;
import 'competition_route_harness.dart';

/// The Riyadh day of 13 December 2026, as the app sends it, and the day after.
const _day = {
  'from': '2026-12-12T21:00:00.000Z',
  'to': '2026-12-13T21:00:00.000Z',
};
const _nextDay = {
  'from': '2026-12-13T21:00:00.000Z',
  'to': '2026-12-14T21:00:00.000Z',
};

final class _Predictions extends Mock implements FixturePredictionRepository {}

/// Scores only when a fixture is asked for, so an empty window shows.
final class _Totals implements FixtureTotalsReader {
  @override
  Future<Result<List<ParticipantFixtureTotals>>> totalsFor(
    List<FixtureRef> fixtures,
  ) async => Result.ok([
    if (fixtures.isNotEmpty)
      (ParticipantFixtureTotals.of(
                participantId: const ParticipantId(kParticipantId),
                totalPoints: 6,
                fixturesScored: 1,
                exactCount: 1,
                decidedCount: 1,
              )
              as Ok<ParticipantFixtureTotals>)
          .value,
  ]);
}

Participant _participant() => Participant.fromStored(
  id: const ParticipantId(kParticipantId),
  seasonId: const SeasonId(kSeasonId),
  userId: const UserId(kUserId),
  status: ParticipantStatus.active,
  joinedAt: DateTime.utc(2026, 10),
);

CompositionRoot _root() {
  final groups = InMemoryGroupRepository()
    ..seedMembership(
      GroupMembership.fromStored(
        id: const GroupMembershipId(kMemberMembershipId),
        groupId: const GroupId(kGroupId),
        userId: const UserId(kUserId),
        role: GroupRole.member,
        joinedAt: DateTime.utc(2026, 10),
      ),
    );
  final competition = InMemoryCompetitionRepository();
  competition.participants.add(_participant());
  final predictions = _Predictions();
  when(
    () => predictions.listSeasonFixtures(const SeasonId(kSeasonId)),
  ).thenAnswer((_) async => const Result.ok([FixtureRef(kFixtureId)]));
  final schedules = InMemoryFixtureScheduleRepository()
    ..seed(
      FixtureSchedule.fromStored(
        fixture: const FixtureRef(kFixtureId),
        homeTeam: 'Home',
        awayTeam: 'Away',
        kickoffAt: DateTime.utc(2026, 12, 13, 12),
      ),
    );
  return CompositionRoot.forTesting(
    getGroupMonthBoard: GetGroupMonthBoard(
      groups: groups,
      competition: competition,
      fixturePredictions: predictions,
      totals: _Totals(),
      participants: InMemoryParticipantReader()..add(_participant()),
      schedules: schedules,
    ),
  );
}

Future<Response> _get(Map<String, String> query) => route.onRequest(
  wireContext(
    root: _root(),
    principal: userPrincipal(),
    method: HttpMethod.get,
    queryParameters: query,
  ),
  kGroupId,
  kSeasonId,
);

Future<List<Object?>> _entries(Map<String, String> query) async {
  final response = await _get(query);
  expect(response.statusCode, HttpStatus.ok);
  return (await decodeBody(response))['entries']! as List<Object?>;
}

/// `GET /groups/{id}/seasons/{seasonId}/month-board?from=&to=` -- the group's
/// day board (sqd07b) through the real wiring.
void main() {
  test('the window reaches the board: the day of the match', () async {
    final entries = await _entries(_day);

    expect(entries, hasLength(1));
    expect((entries.single! as Map<String, Object?>)['total_points'], 6);
  });

  test('a day with no match is an empty board', () async {
    expect(await _entries(_nextDay), isEmpty);
  });

  test('a bad window is a 400 with its own code', () async {
    for (final Map<String, String> query in [
      {'from': 'soon', 'to': _day['to']!},
      {'from': _day['from']!, 'to': ''},
      {'from': _day['from']!},
      {'from': _day['to']!, 'to': _day['from']!},
    ]) {
      final response = await _get(query);

      expect(response.statusCode, HttpStatus.badRequest, reason: '$query');
      expect(
        (await decodeBody(response))['code'],
        'leaderboard.invalid_window',
      );
    }
  });

  test('the season board reads the same text the same way', () async {
    final response = await season_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(),
        principal: userPrincipal(),
        method: HttpMethod.get,
        queryParameters: const {'from': 'soon'},
      ),
      kSeasonId,
    );

    expect(response.statusCode, HttpStatus.badRequest);
    expect((await decodeBody(response))['code'], 'leaderboard.invalid_window');
  });
}
