/// NK447a: absence in groups 1 to 16 from January 2027. Round 1 takes a
/// player down at once; later rounds warn first, then take him down.
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

// NK447a_new
UserId _u(int i) =>
    UserId('00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}');

final DateTime _january = DateTime.utc(2027);

H2hCountedRound _round(int n, {bool present = true, DateTime? month}) =>
    H2hCountedRound(
      roundId: H2hRoundId(
        '20000000-0000-4000-8000-${n.toString().padLeft(12, '0')}',
      ),
      monthStart: month ?? _january,
      number: n,
      day: DateTime.utc(2027, 1, n),
      present: present ? {_u(1)} : {_u(2)},
    );

H2hJanuaryAbsence _of(List<H2hCountedRound> counted, {int fromRound = 1}) =>
    H2hJanuaryAbsencePolicy.absenceOf(
      seat: H2hHeldSeat(
        userId: _u(1),
        leagueId: H2hLeagueId('10000000-0000-4000-8000-000000000001'),
        groupIndex: 0,
        slot: 0,
        fromRound: fromRound,
      ),
      counted: counted,
      monthStart: _january,
    );

List<int> _numbers(H2hJanuaryAbsence absence) => [
  for (final round in absence.absentRounds) round.number,
];

void main() {
  test('the rules open with January 2027', () {
    expect(H2hJanuaryAbsencePolicy.appliesTo(DateTime.utc(2026, 12)), isFalse);
    expect(H2hJanuaryAbsencePolicy.appliesTo(_january), isTrue);
    expect(H2hJanuaryAbsencePolicy.appliesTo(DateTime.utc(2027, 6)), isTrue);
  });

  test('the top groups are 1 to 16', () {
    expect(H2hJanuaryAbsencePolicy.isTopGroup(0), isFalse);
    expect(H2hJanuaryAbsencePolicy.isTopGroup(1), isTrue);
    expect(H2hJanuaryAbsencePolicy.isTopGroup(16), isTrue);
    expect(H2hJanuaryAbsencePolicy.isTopGroup(17), isFalse);
  });

  test('a player who keeps playing is left alone', () {
    final absence = _of([_round(1), _round(2)]);

    expect(absence.verdict, H2hJanuaryVerdict.none);
    expect(absence.absentRounds, isEmpty);
  });

  test('missing round 1 takes him down at once', () {
    final absence = _of([_round(1, present: false)]);

    expect(absence.verdict, H2hJanuaryVerdict.relegateOpening);
    expect(_numbers(absence), [1]);
  });

  test('a missed round 1 stays due after he plays again', () {
    final absence = _of([_round(1, present: false), _round(2)]);

    expect(absence.verdict, H2hJanuaryVerdict.relegateOpening);
  });

  test('the first missed round after round 1 is a warning', () {
    final absence = _of([_round(1), _round(2), _round(3, present: false)]);

    expect(absence.verdict, H2hJanuaryVerdict.warn);
    expect(_numbers(absence), [3]);
  });

  test('missing the next round too takes him down', () {
    final absence = _of([
      _round(1),
      _round(2),
      _round(3, present: false),
      _round(4, present: false),
    ]);

    expect(absence.verdict, H2hJanuaryVerdict.relegate);
    expect(_numbers(absence), [3, 4]);
  });

  test('a round played in between starts again with a warning', () {
    final absence = _of([
      _round(1),
      _round(2, present: false),
      _round(3),
      _round(4, present: false),
    ]);

    expect(absence.verdict, H2hJanuaryVerdict.warn);
    expect(_numbers(absence), [4]);
  });

  test('a round left out of the count does not break the run', () {
    // Round 3 was excused: the caller does not hand it in.
    final absence = _of([
      _round(1),
      _round(2, present: false),
      _round(4, present: false),
    ]);

    expect(absence.verdict, H2hJanuaryVerdict.relegate);
    expect(_numbers(absence), [2, 4]);
  });

  test('December absences are not carried into January', () {
    final absence = _of([
      _round(19, present: false, month: DateTime.utc(2026, 12)),
      _round(1),
      _round(2, present: false),
    ]);

    expect(absence.verdict, H2hJanuaryVerdict.warn);
    expect(_numbers(absence), [2]);
  });

  test('rounds before he took the seat do not count', () {
    final counted = [
      _round(1, present: false),
      _round(2, present: false),
      _round(3, present: false),
    ];

    final absence = _of(counted, fromRound: 3);

    expect(absence.verdict, H2hJanuaryVerdict.warn);
    expect(_numbers(absence), [3]);
  });
}
