import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08c4a
const _u1 = UserId('u-01');
const _u2 = UserId('u-02');
const _u3 = UserId('u-03');
const _u4 = UserId('u-04');
const _u5 = UserId('u-05');
const _u6 = UserId('u-06');

GroupDuelMeeting _meet(UserId first, UserId second, int a, int b) =>
    GroupDuelMeeting(
      first: first,
      second: second,
      firstPoints: a,
      secondPoints: b,
      result: a == b
          ? GroupDuelResult.draw
          : (a > b ? GroupDuelResult.firstWins : GroupDuelResult.secondWins),
    );

List<GroupDuelStandingRow> _rows({
  required List<UserId> roster,
  required List<GroupDuelMeeting> meetings,
}) {
  final result = GroupDuelStandings.of(roster: roster, meetings: meetings);
  return switch (result) {
    Ok<List<GroupDuelStandingRow>>(:final value) => value,
    Err<List<GroupDuelStandingRow>>(:final error) => fail(
      'unexpected error: ${error.code}',
    ),
  };
}

String _code({
  required List<UserId> roster,
  required List<GroupDuelMeeting> meetings,
}) {
  final result = GroupDuelStandings.of(roster: roster, meetings: meetings);
  return switch (result) {
    Ok<List<GroupDuelStandingRow>>() => fail('expected an error'),
    Err<List<GroupDuelStandingRow>>(:final error) => error.code,
  };
}

List<String> _ids(List<GroupDuelStandingRow> rows) => [
  for (final row in rows) row.userId.value,
];

List<int> _ranks(List<GroupDuelStandingRow> rows) => [
  for (final row in rows) row.rank,
];

void main() {
  test('no duel yet: everyone has an empty line, level, by user id', () {
    final rows = _rows(roster: [_u2, _u1], meetings: const []);
    expect(_ids(rows), ['u-01', 'u-02']);
    expect(_ranks(rows), [1, 1]);
    for (final row in rows) {
      expect(row.played, 0);
      expect(row.leaguePoints, 0);
      expect(row.pointsFor, 0);
    }
  });

  test('counts wins, draws, losses, daily and league points', () {
    final rows = _rows(
      roster: [_u1, _u2, _u3, _u4],
      meetings: [
        _meet(_u1, _u2, 5, 3),
        _meet(_u3, _u4, 2, 2),
        _meet(_u1, _u3, 1, 4),
        _meet(_u2, _u4, 6, 0),
      ],
    );
    expect(_ids(rows), ['u-03', 'u-02', 'u-01', 'u-04']);
    expect(_ranks(rows), [1, 2, 3, 4]);

    final third = rows[0];
    expect(third.played, 2);
    expect(third.wins, 1);
    expect(third.draws, 1);
    expect(third.losses, 0);
    expect(third.pointsFor, 6);
    expect(third.leaguePoints, 4);

    final fourth = rows[3];
    expect(fourth.draws, 1);
    expect(fourth.losses, 1);
    expect(fourth.pointsFor, 2);
    expect(fourth.leaguePoints, 1);
  });

  test('level league points: more daily points rank higher', () {
    final rows = _rows(
      roster: [_u1, _u2, _u3, _u4],
      meetings: [
        _meet(_u1, _u2, 5, 3),
        _meet(_u3, _u4, 2, 2),
        _meet(_u1, _u3, 1, 4),
        _meet(_u2, _u4, 6, 0),
      ],
    );
    final u1 = rows.firstWhere((row) => row.userId == _u1);
    final u2 = rows.firstWhere((row) => row.userId == _u2);
    expect(u1.leaguePoints, u2.leaguePoints);
    expect(u1.wins, u2.wins);
    expect(u2.rank, lessThan(u1.rank));
  });

  test('level league points: more wins rank above more daily points', () {
    final rows = _rows(
      roster: [_u1, _u2, _u3, _u4, _u5, _u6],
      meetings: [
        _meet(_u2, _u3, 3, 3),
        _meet(_u2, _u4, 3, 3),
        _meet(_u2, _u5, 3, 3),
        _meet(_u1, _u6, 2, 1),
      ],
    );
    expect(_ids(rows), ['u-01', 'u-02', 'u-03', 'u-04', 'u-05', 'u-06']);
    expect(rows[0].leaguePoints, 3);
    expect(rows[1].leaguePoints, 3);
    expect(rows[0].pointsFor, lessThan(rows[1].pointsFor));
    expect(_ranks(rows), [1, 2, 3, 3, 3, 6]);
  });

  test('members level on every key share a place; the next is skipped', () {
    final rows = _rows(
      roster: [_u3, _u2, _u1],
      meetings: [_meet(_u1, _u2, 3, 3)],
    );
    expect(_ids(rows), ['u-01', 'u-02', 'u-03']);
    expect(_ranks(rows), [1, 1, 3]);
    expect(rows[2].played, 0);
  });

  test('the roster order never changes the standings', () {
    final meetings = [
      _meet(_u1, _u2, 5, 3),
      _meet(_u3, _u4, 2, 2),
      _meet(_u1, _u3, 1, 4),
    ];
    final a = _rows(roster: [_u1, _u2, _u3, _u4], meetings: meetings);
    final b = _rows(roster: [_u4, _u3, _u2, _u1], meetings: meetings);
    expect(_ids(a), _ids(b));
    expect(_ranks(a), _ranks(b));
  });

  test('a member listed twice is refused', () {
    expect(
      _code(roster: [_u1, _u1], meetings: const []),
      'group_duel.duplicate_member',
    );
  });

  test('a member facing themselves is refused', () {
    expect(
      _code(roster: [_u1, _u2], meetings: [_meet(_u1, _u1, 1, 1)]),
      'group_duel.self_duel',
    );
  });

  test('a duel with someone outside the roster is refused', () {
    const outsider = UserId('u-09');
    expect(
      _code(roster: [_u1, _u2], meetings: [_meet(_u1, outsider, 2, 1)]),
      'group_duel.not_in_roster',
    );
    expect(
      _code(roster: [_u1, _u2], meetings: [_meet(outsider, _u2, 2, 1)]),
      'group_duel.not_in_roster',
    );
  });

  test('negative points are refused', () {
    const meeting = GroupDuelMeeting(
      first: _u1,
      second: _u2,
      firstPoints: -1,
      secondPoints: 3,
      result: GroupDuelResult.secondWins,
    );
    expect(
      _code(roster: [_u1, _u2], meetings: [meeting]),
      'group_duel.invalid_points',
    );
  });

  test('a stored result that disagrees with the points is refused', () {
    const wrongWinner = GroupDuelMeeting(
      first: _u1,
      second: _u2,
      firstPoints: 5,
      secondPoints: 3,
      result: GroupDuelResult.secondWins,
    );
    const wrongDraw = GroupDuelMeeting(
      first: _u1,
      second: _u2,
      firstPoints: 4,
      secondPoints: 4,
      result: GroupDuelResult.firstWins,
    );
    expect(
      _code(roster: [_u1, _u2], meetings: [wrongWinner]),
      'group_duel.result_mismatch',
    );
    expect(
      _code(roster: [_u1, _u2], meetings: [wrongDraw]),
      'group_duel.result_mismatch',
    );
  });

  test('the returned list cannot be changed', () {
    final rows = _rows(roster: [_u1, _u2], meetings: const []);
    expect(rows.removeLast, throwsUnsupportedError);
  });
}
