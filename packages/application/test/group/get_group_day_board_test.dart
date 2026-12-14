/// A friends' group's day board (sqd07a): the month board narrowed to the
/// matches that kick off inside the window, members only, and in step with
/// the season's "today" board over the same window.
library;

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../competition/fake_competition_repository.dart';
import '../competition/fakes.dart' show userPrincipal;
import '../prediction/fake_fixture_prediction_repository.dart';
import '../prediction/fake_fixture_schedule_repository.dart';
import '../scoring/fakes.dart' show scoringParticipant;
import 'fakes.dart' show InMemoryGroupRepository;

const _group = '11111111-1111-1111-1111-111111111111';
const _season = '22222222-2222-2222-2222-222222222222';
const _atOpen = '33333333-0000-0000-0000-000000000001';
const _evening = '33333333-0000-0000-0000-000000000002';
const _atClose = '33333333-0000-0000-0000-000000000003';
const _unscheduled = '33333333-0000-0000-0000-000000000004';
const _me = '41111111-1111-1111-1111-111111111111';
const _friend = '42222222-1111-1111-1111-111111111111';
const _stranger = '43333333-1111-1111-1111-111111111111';
const _pMe = '51111111-1111-1111-1111-111111111111';
const _pFriend = '52222222-1111-1111-1111-111111111111';
const _pStranger = '53333333-1111-1111-1111-111111111111';

/// The Riyadh day of 13 December 2026, as the app sends it.
final DateTime _from = DateTime.utc(2026, 12, 12, 21);
final DateTime _to = DateTime.utc(2026, 12, 13, 21);

const Map<String, Map<String, int>> _points = {
  _atOpen: {_pStranger: 10, _pFriend: 3, _pMe: 5},
  _evening: {_pStranger: 10, _pFriend: 3},
  _atClose: {_pMe: 30},
  _unscheduled: {_pMe: 40},
};

/// Sums only the fixtures asked for, so the window shows in the numbers.
final class _Totals implements FixtureTotalsReader {
  @override
  Future<Result<List<ParticipantFixtureTotals>>> totalsFor(
    List<FixtureRef> fixtures,
  ) async {
    final Map<String, List<int>> lines = <String, List<int>>{};
    for (final FixtureRef fixture in fixtures) {
      for (final MapEntry<String, int> e in _points[fixture.value]!.entries) {
        lines.putIfAbsent(e.key, () => <int>[]).add(e.value);
      }
    }
    return Result.ok([
      for (final MapEntry<String, List<int>> line in lines.entries)
        (ParticipantFixtureTotals.of(
                  participantId: ParticipantId(line.key),
                  totalPoints: line.value.fold<int>(0, (a, b) => a + b),
                  fixturesScored: line.value.length,
                  exactCount: 0,
                  decidedCount: line.value.length,
                )
                as Ok<ParticipantFixtureTotals>)
            .value,
    ]);
  }
}

final class _Participants implements ParticipantReader {
  @override
  Future<Result<Participant?>> findParticipantById(ParticipantId id) async =>
      const Result.ok(null);

  @override
  Future<Result<Map<String, String>>> findDisplayNames(
    List<ParticipantId> ids,
  ) async => Result.ok({for (final ParticipantId id in ids) id.value: 'P'});

  @override
  Future<Result<Map<String, ParticipantAvatarRef>>> findAvatarRefs(
    List<ParticipantId> ids,
  ) async => const Result.ok({});
}

final class _NoSnapshots implements RankSnapshotReader {
  @override
  Future<Result<Map<String, int>>> latestRanks(SeasonId seasonId) async =>
      const Result.ok({});
}

GroupMembership _member(String id, String user) => GroupMembership.fromStored(
  id: GroupMembershipId(id),
  groupId: const GroupId(_group),
  userId: UserId(user),
  role: GroupRole.member,
  joinedAt: DateTime.utc(2026, 10),
);

FakeCompetitionRepository _competition() => FakeCompetitionRepository()
  ..seedParticipant(
    scoringParticipant(id: _pMe, seasonId: _season, userId: _me),
  )
  ..seedParticipant(
    scoringParticipant(id: _pFriend, seasonId: _season, userId: _friend),
  )
  ..seedParticipant(
    scoringParticipant(id: _pStranger, seasonId: _season, userId: _stranger),
  );

FakeFixturePredictionRepository _predictions() {
  final predictions = FakeFixturePredictionRepository();
  var order = 0;
  for (final String id in _points.keys) {
    order++;
    predictions.seedSeasonFixture(
      SeasonFixture.fromStored(
        seasonId: const SeasonId(_season),
        fixture: FixtureRef(id),
        displayOrder: order,
      ),
    );
  }
  return predictions;
}

FakeFixtureScheduleRepository _schedules() {
  final schedules = FakeFixtureScheduleRepository();
  for (final (String id, DateTime kickoff) in [
    (_atOpen, _from),
    (_evening, _from.add(const Duration(hours: 20))),
    (_atClose, _to),
  ]) {
    schedules.seed(
      FixtureSchedule.fromStored(
        fixture: FixtureRef(id),
        homeTeam: 'Home',
        awayTeam: 'Away',
        kickoffAt: kickoff,
      ),
    );
  }
  return schedules;
}

GetGroupMonthBoard _useCase() => GetGroupMonthBoard(
  groups: InMemoryGroupRepository()
    ..seedMembership(_member('61111111-1111-1111-1111-111111111111', _me))
    ..seedMembership(_member('62222222-1111-1111-1111-111111111111', _friend))
    ..seedParticipant(_season, _me, _pMe)
    ..seedParticipant(_season, _friend, _pFriend)
    ..seedParticipant(_season, _stranger, _pStranger),
  competition: _competition(),
  fixturePredictions: _predictions(),
  totals: _Totals(),
  participants: _Participants(),
  schedules: _schedules(),
);

Future<Result<FixtureLeaderboard>> _read({
  DateTime? from,
  DateTime? to,
  String user = _me,
}) => _useCase()(
  principal: userPrincipal(user),
  groupId: _group,
  seasonId: _season,
  fromUtc: from,
  toUtc: to,
);

List<(int, String, int)> _rows(Result<FixtureLeaderboard> result) => [
  for (final FixtureLeaderboardEntry e
      in (result as Ok<FixtureLeaderboard>).value.entries)
    (e.rank, e.participantId.value, e.totalPoints),
];

void main() {
  test('the day counts only the matches of the window, members only', () async {
    expect(_rows(await _read(from: _from, to: _to)), [
      (1, _pFriend, 6),
      (2, _pMe, 5),
    ]);
  });

  test('without a window it is still the month board', () async {
    expect(_rows(await _read()), [(1, _pMe, 75), (2, _pFriend, 6)]);
  });

  test('members stand as on the today board of the season', () async {
    final season =
        await GetSeasonFixtureLeaderboard(
          competitionRepository: _competition(),
          fixturePredictionRepository: _predictions(),
          fixtureTotalsReader: _Totals(),
          fixtureScheduleRepository: _schedules(),
          participantReader: _Participants(),
          rankSnapshotReader: _NoSnapshots(),
        )(
          principal: userPrincipal(_me),
          seasonId: _season,
          fromUtc: _from,
          toUtc: _to,
        );
    final group = await _read(from: _from, to: _to);

    expect(
      [
        for (final (_, String id, int points) in _rows(season))
          if (id != _pStranger) (id, points),
      ],
      [for (final (_, String id, int points) in _rows(group)) (id, points)],
    );
  });

  test('a day with no match is an empty board', () async {
    final result = await _read(
      from: _from.add(const Duration(days: 5)),
      to: _to.add(const Duration(days: 5)),
    );

    expect(_rows(result), isEmpty);
  });

  test('a half or reversed window is refused', () async {
    for (final (DateTime? from, DateTime? to) in [
      (_from, null),
      (null, _to),
      (_to, _from),
      (_from, _from),
    ]) {
      final result = await _read(from: from, to: to);

      expect(
        (result as Err<FixtureLeaderboard>).error.code,
        'leaderboard.invalid_window',
      );
    }
  });

  test('someone outside the group is refused the day too', () async {
    final result = await _read(from: _from, to: _to, user: _stranger);

    expect(
      (result as Err<FixtureLeaderboard>).error.code,
      'group.not_a_member',
    );
  });
}
