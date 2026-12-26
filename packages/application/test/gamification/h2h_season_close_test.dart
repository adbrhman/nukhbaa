/// NKtg09p: closing a month of the season plan (January 2027 on) records
/// the first two of a group past 16 as promoted.
library;

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'h2h_fakes.dart';

final _january = DateTime.utc(2027);

/// 2027-02-01 03:30 Riyadh: half an hour past January's grace.
final _afterGrace = DateTime.utc(2027, 2, 1, 0, 30);

const _cup = H2hLeagueId('11111111-1111-4111-8111-111111111111');
const _lower = H2hLeagueId('22222222-2222-4222-8222-222222222222');

H2hRound _round(int number) => H2hRound(
  id: H2hRoundId(
    '33333333-3333-4333-8333-${number.toString().padLeft(12, '0')}',
  ),
  monthStart: _january,
  number: number,
  day: DateTime.utc(2027, 1, number),
  fixtureCount: 8,
  approvedBy: null,
  lockedAt: DateTime.utc(2027, 1, number, 12),
);

/// A group of [users], each scoring less than the one before in all 19
/// rounds.
H2hGroupSheet _sheet(List<int> users) => H2hGroupSheet(
  members: [
    for (var i = 0; i < users.length; i++)
      H2hMember(
        userId: userNo(users[i]),
        slot: i,
        joinedAt: DateTime.utc(2027, 1, 1, 0, i),
      ),
  ],
  scores: [
    for (var round = 1; round <= 19; round++)
      for (var i = 0; i < users.length; i++)
        H2hRoundScore(
          userId: userNo(users[i]),
          round: round,
          points: 40 - 2 * i,
          exactCount: 0,
          predictedCount: 8,
        ),
  ],
  settledRounds: <int>{for (var round = 1; round <= 19; round++) round},
  voidRounds: const <int>{},
);

H2hDrawnGroup _group(
  H2hLeagueId id,
  H2hDivision division,
  int index,
  List<int> users,
) => H2hDrawnGroup(
  leagueId: id,
  group: H2hDrawGroup(
    division: division,
    groupIndex: index,
    seats: [
      for (var i = 0; i < users.length; i++)
        H2hDrawSeat(userId: userNo(users[i]), slot: i),
    ],
  ),
);

/// January drawn with المجموعة 1 (users 1 to 4) and المجموعة 17
/// ([lower]); closes it and returns each user's payload.
Future<Map<UserId, Map<String, Object?>>> _close(
  List<int> lower, {
  Set<int> idle = const <int>{},
}) async {
  const cup = [1, 2, 3, 4];
  final leagues = FakeH2hLeagueStore();
  leagues.drawn[_january] = [
    _group(_cup, H2hDivision.first, 0, cup),
    _group(_lower, H2hDivision.second, H2hSeasonPlan.firstLowerIndex, lower),
  ];
  leagues.months[_january] = H2hMonthInfo(
    monthStart: _january,
    isPilot: false,
    seatedCount: cup.length + lower.length,
  );
  final rounds = FakeH2hRoundStore();
  for (var number = 1; number <= 19; number++) {
    rounds.addRound(_round(number));
  }
  final sheets = FakeH2hSheetReader();
  sheets.sheets[_cup] = _sheet(cup);
  sheets.sheets[_lower] = _sheet(lower);
  for (final user in [...cup, ...lower]) {
    sheets.activeDays[userNo(user)] = idle.contains(user) ? 2 : 19;
  }
  final events = RecordingEvents();

  final result = await CloseH2hMonth(
    leagues: leagues,
    rounds: rounds,
    sheets: sheets,
    events: events,
    idGenerator: SequenceIds(),
  ).call(now: _afterGrace);

  expect((result as Ok<int>).value, 1);
  return {for (final e in events.recorded) e.userId: e.payload};
}

void main() {
  test('the first two of group 17 are promoted, nobody else', () async {
    final byUser = await _close([11, 12, 13, 14, 15, 16, 17, 18]);

    for (final user in [11, 12]) {
      expect(byUser[userNo(user)]!['outcome'], 'promoted', reason: '$user');
      expect(byUser[userNo(user)]!['reason'], 'table', reason: '$user');
      expect(byUser[userNo(user)]!['next_division'], 1, reason: '$user');
    }
    expect(byUser[userNo(13)]!['outcome'], 'held');
    expect(byUser[userNo(1)]!['rank'], 1);
    expect(byUser[userNo(1)]!['outcome'], 'held');
  });

  test('a group of seven promotes nobody', () async {
    final byUser = await _close([11, 12, 13, 14, 15, 16, 17]);

    expect(byUser[userNo(11)]!['outcome'], 'held');
    expect(byUser[userNo(12)]!['outcome'], 'held');
  });

  test('a top-two player who is not drawn is out, not promoted', () async {
    final byUser = await _close([11, 12, 13, 14, 15, 16, 17, 18], idle: {11});

    expect(byUser[userNo(11)]!['outcome'], 'out');
    expect(byUser[userNo(12)]!['outcome'], 'promoted');
    expect(byUser[userNo(13)]!['outcome'], 'held');
  });
}
