/// NK447c: the January round plan, reserves first and then past group 16.
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

// NK447c_new
UserId _u(int i) =>
    UserId('00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

H2hLeagueId _league(int number) => H2hLeagueId(
  '10000000-0000-4000-8000-${number.toString().padLeft(12, '0')}',
);

final DateTime _january = DateTime.utc(2027);

/// Players 1 and 2 are in group 1, 11 and 12 in group 17; 21 and 22 are
/// reserves.
const Set<int> _all = {1, 2, 11, 12, 21, 22};

H2hCountedRound _round(int n, {Set<int> absent = const {}}) => H2hCountedRound(
  roundId: H2hRoundId(
    '20000000-0000-4000-8000-${n.toString().padLeft(12, '0')}',
  ),
  monthStart: _january,
  number: n,
  day: DateTime.utc(2027, 1, n),
  present: {
    for (final i in _all)
      if (!absent.contains(i)) _u(i),
  },
);

H2hAbsenceGroup _group(int number, List<int> players) => H2hAbsenceGroup(
  leagueId: _league(number),
  number: number,
  seats: [
    for (var slot = 0; slot < players.length; slot++)
      H2hHeldSeat(
        userId: _u(players[slot]),
        leagueId: _league(number),
        groupIndex: number - 1,
        slot: slot,
      ),
  ],
);

H2hJanuaryPlan _plan(
  List<H2hCountedRound> counted, {
  List<int> reserves = const [21, 22],
  List<(int, int)> vacant = const [(17, 5)],
  Set<int> alreadyOut = const {},
  Set<int> alreadyIn = const {},
  Set<int> repeats = const {},
  DateTime? monthStart,
}) => H2hJanuaryPlanner.plan(
  groups: [
    _group(18, const []),
    _group(17, [11, 12]),
    _group(1, [1, 2]),
  ],
  vacant: [
    for (final (group, slot) in vacant)
      H2hVacantSeat(leagueId: _league(group), groupNumber: group, slot: slot),
  ],
  reserves: [for (final i in reserves) _u(i)],
  counted: counted,
  monthStart: monthStart ?? _january,
  december: const {},
  alreadyOut: {for (final i in alreadyOut) _u(i)},
  alreadyIn: {for (final i in alreadyIn) _u(i)},
  wouldRepeat: (relegated, seat) => repeats.any((i) => seat.userId == _u(i)),
);

List<(UserId, UserId)> _swaps(H2hJanuaryPlan plan) => [
  for (final move in plan.moves) (move.out, move.substitute),
];

void main() {
  test('nothing happens before January 2027', () {
    final plan = _plan([
      _round(1, absent: {1}),
    ], monthStart: DateTime.utc(2026, 12));

    expect(plan.moves, isEmpty);
    expect(plan.warnings, isEmpty);
  });

  test('a reserve replaces the player who missed round 1', () {
    final plan = _plan([
      _round(1, absent: {1}),
    ]);

    expect(_swaps(plan), [(_u(1), _u(21))]);
    expect(plan.moves.single.substituteSeat, isNull);
    expect(plan.moves.single.downLeagueId, _league(17));
    expect(plan.moves.single.downSlot, 5);
  });

  test('with no vacant seat he joins the end of the last group', () {
    final plan = _plan([
      _round(1, absent: {1}),
    ], vacant: const []);

    expect(plan.moves.single.downLeagueId, _league(18));
    expect(plan.moves.single.downSlot, isNull);
  });

  test('when the reserves run out, group 17 and up send the rest', () {
    final plan = _plan(
      [
        _round(1, absent: {1, 2}),
      ],
      reserves: [21],
    );

    expect(_swaps(plan), [(_u(1), _u(21)), (_u(2), _u(11))]);
    expect(plan.moves.last.substituteSeat?.userId, _u(11));
    expect(plan.moves.last.downLeagueId, _league(17));
    expect(plan.moves.last.downSlot, 0);
  });

  test('a reserve who missed the last day is passed over', () {
    final plan = _plan([
      _round(1, absent: {1, 21}),
    ]);

    expect(_swaps(plan), [(_u(1), _u(22))]);
  });

  test('the first missed round after round 1 only warns', () {
    final plan = _plan([
      _round(1),
      _round(2, absent: {1}),
    ]);

    expect(plan.moves, isEmpty);
    expect(plan.warnings.single.seat.userId, _u(1));
    expect(plan.warnings.single.round.number, 2);
  });

  test('two in a row swap him with group 17, never a reserve', () {
    final plan = _plan([
      _round(1),
      _round(2, absent: {1}),
      _round(3, absent: {1}),
    ]);

    expect(_swaps(plan), [(_u(1), _u(11))]);
    expect(plan.moves.single.verdict, H2hJanuaryVerdict.relegate);
  });

  test('a substitute who missed the latest day is passed over', () {
    final plan = _plan([
      _round(1),
      _round(2, absent: {1}),
      _round(3, absent: {1, 11}),
    ]);

    expect(_swaps(plan), [(_u(1), _u(12))]);
  });

  test('with nobody to take the seat he stays for now', () {
    final plan = _plan([
      _round(1, absent: {1, 11, 12}),
    ], reserves: const []);

    expect(plan.moves, isEmpty);
    expect(plan.unfilled.single.out, _u(1));
  });

  test('a substitute who would repeat an opponent is passed over', () {
    final plan = _plan(
      [
        _round(1, absent: {1}),
      ],
      reserves: const [],
      repeats: {11},
    );

    expect(_swaps(plan), [(_u(1), _u(12))]);
  });

  test('a player who came up can still go down', () {
    final plan = _plan(
      [
        _round(1),
        _round(2, absent: {1}),
        _round(3, absent: {1}),
      ],
      alreadyIn: {1},
    );

    expect(_swaps(plan), [(_u(1), _u(11))]);
  });

  test('a player already moved down is not moved again', () {
    final plan = _plan(
      [
        _round(1, absent: {1}),
      ],
      alreadyOut: {1},
    );

    expect(plan.moves, isEmpty);
    expect(plan.unfilled, isEmpty);
  });
}
