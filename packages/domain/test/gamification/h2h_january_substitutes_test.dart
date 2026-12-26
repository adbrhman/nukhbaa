/// NK447b: who may come up from the groups after 16, and in what order.
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

// NK447b_new
UserId _u(int i) =>
    UserId('00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

final DateTime _january = DateTime.utc(2027);

H2hCountedRound _round(int n, Set<int> present, {DateTime? month}) =>
    H2hCountedRound(
      roundId: H2hRoundId(
        '20000000-0000-4000-8000-${n.toString().padLeft(12, '0')}',
      ),
      monthStart: month ?? _january,
      number: n,
      day: DateTime.utc(2027, 1, n),
      present: {for (final i in present) _u(i)},
    );

H2hAbsenceGroup _group(int number, List<int> players) {
  final leagueId = H2hLeagueId(
    '10000000-0000-4000-8000-${number.toString().padLeft(12, '0')}',
  );
  return H2hAbsenceGroup(
    leagueId: leagueId,
    number: number,
    seats: [
      for (var slot = 0; slot < players.length; slot++)
        H2hHeldSeat(
          userId: _u(players[slot]),
          leagueId: leagueId,
          groupIndex: number - 1,
          slot: slot,
        ),
    ],
  );
}

H2hCommitment _record({
  int absent = 0,
  int predicted = 50,
  int exact = 5,
  int outcomes = 10,
}) => H2hCommitment(
  absentRounds: absent,
  predicted: predicted,
  exact: exact,
  outcomes: outcomes,
  points: 0,
);

List<UserId> _rank({
  required List<H2hAbsenceGroup> groups,
  List<H2hCountedRound>? counted,
  Map<int, H2hCommitment> december = const {},
  Set<int> excluded = const {},
}) => [
  for (final seat in H2hJanuarySubstitutes.rank(
    groups: groups,
    counted:
        counted ??
        [
          _round(1, {1, 2, 3, 4}),
        ],
    monthStart: _january,
    december: {for (final e in december.entries) _u(e.key): e.value},
    excluded: {for (final i in excluded) _u(i)},
  ))
    seat.userId,
];

void main() {
  test('only groups after 16 send a substitute', () {
    final ranked = _rank(
      groups: [
        _group(16, [1]),
        _group(17, [2]),
        _group(18, [3]),
      ],
    );

    expect(ranked, [_u(2), _u(3)]);
  });

  test('a substitute predicted the last day played', () {
    final ranked = _rank(
      groups: [
        _group(17, [1, 2]),
      ],
      counted: [
        _round(2, {2}),
        _round(1, {1, 2}),
      ],
    );

    expect(ranked, [_u(2)]);
  });

  test('missing the first day does not keep a later player out', () {
    final ranked = _rank(
      groups: [
        _group(17, [1, 2]),
      ],
      counted: [
        _round(1, {2}),
        _round(2, {1}),
      ],
    );

    expect(ranked, [_u(1)]);
  });

  test('nobody comes up before a January round is counted', () {
    final ranked = _rank(
      groups: [
        _group(17, [1]),
      ],
      counted: [
        _round(19, {1}, month: DateTime.utc(2026, 12)),
      ],
    );

    expect(ranked, isEmpty);
  });

  test('December absences, then predictions, decide first', () {
    final ranked = _rank(
      groups: [
        _group(17, [1, 2, 3]),
      ],
      december: {
        1: _record(absent: 1, predicted: 90),
        2: _record(predicted: 40),
        3: _record(predicted: 60),
      },
    );

    expect(ranked, [_u(3), _u(2), _u(1)]);
  });

  test('then exact scorelines, then right outcomes', () {
    final ranked = _rank(
      groups: [
        _group(17, [1, 2, 3]),
      ],
      december: {
        1: _record(exact: 4, outcomes: 30),
        2: _record(exact: 6, outcomes: 8),
        3: _record(exact: 6, outcomes: 9),
      },
    );

    expect(ranked, [_u(3), _u(2), _u(1)]);
  });

  test('a player with no December record comes last', () {
    final ranked = _rank(
      groups: [
        _group(17, [1, 2]),
      ],
      december: {2: _record(absent: 9, predicted: 1)},
    );

    expect(ranked, [_u(2), _u(1)]);
  });

  test('players already moved or chosen are passed over', () {
    final ranked = _rank(
      groups: [
        _group(17, [1, 2]),
      ],
      excluded: {1},
    );

    expect(ranked, [_u(2)]);
  });
}
