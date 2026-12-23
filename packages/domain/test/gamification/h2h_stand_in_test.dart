/// The stand-in of an absent opponent from January 2027 (NK450).
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

UserId _user(int n) =>
    UserId('00000000-0000-4000-9000-${n.toString().padLeft(12, '0')}');

final _users = [for (var i = 0; i < 4; i++) _user(i)];

final _rounds = [
  for (var n = 1; n <= 3; n++)
    H2hRoundRef(number: n, day: DateTime.utc(2027, 1, n)),
];

/// Everybody plays every round, except the first player in [missed].
List<H2hStanding> _table(
  Set<int> missed, {
  bool standIns = true,
  List<H2hRoundRef>? rounds,
}) => H2hLeaguePolicy.table(
  capacity: 4,
  members: [
    for (var s = 0; s < 4; s++)
      H2hMember(userId: _users[s], slot: s, joinedAt: DateTime.utc(2027)),
  ],
  rounds: rounds ?? _rounds,
  scores: [
    for (var n = 1; n <= 3; n++)
      for (var s = 0; s < 4; s++)
        if (s != 0 || !missed.contains(n))
          H2hRoundScore(
            userId: _users[s],
            round: n,
            points: s + 1,
            exactCount: 0,
            predictedCount: 1,
          ),
  ],
  standIns: standIns,
);

/// The matches of [round] that used a stand-in.
List<H2hMatch> _stoodIn(List<H2hStanding> table, int round) => [
  for (final standing in table)
    for (final match in standing.matches)
      if (match.round == round && match.standInId != null) match,
];

void main() {
  test('a first absence gives the opponent alone a stand-in', () {
    final table = _table({2});

    final match = _stoodIn(table, 2).single;
    expect(match.opponentId, _users[0]);
    expect(match.standInId, isNot(_users[0]));
    final absent = table.firstWhere((s) => s.userId == _users[0]);
    expect(
      absent.matches.firstWhere((m) => m.round == 2).result,
      H2hMatchResult.loss,
    );
  });

  test('no stand-in in round 1, on a second absence, or when switched off', () {
    expect(_stoodIn(_table({1}), 1), isEmpty);
    expect(_stoodIn(_table({2, 3}), 3), isEmpty);
    expect(_stoodIn(_table({2}, standIns: false), 2), isEmpty);
  });

  test('one round read alone names the same stand-in', () {
    final whole = _stoodIn(_table({3}), 3).single;
    final alone = _stoodIn(_table({3}, rounds: [_rounds[2]]), 3).single;

    expect(alone.standInId, whole.standInId);
  });

  test('only groups 1 to 16 from January 2027', () {
    bool uses(DateTime month, H2hDivision division, int index) =>
        H2hLeaguePolicy.usesStandIns(
          monthStart: month,
          division: division,
          groupIndex: index,
        );

    expect(uses(DateTime.utc(2027), H2hDivision.second, 6), isTrue);
    expect(uses(DateTime.utc(2027), H2hDivision.second, 7), isFalse);
    expect(uses(DateTime.utc(2026, 12), H2hDivision.first, 0), isFalse);
  });
}
