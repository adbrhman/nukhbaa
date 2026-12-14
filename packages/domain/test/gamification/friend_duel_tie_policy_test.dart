import 'dart:math';

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

T _ok<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => fail('unexpected error: ${error.code}'),
};

String _code<T>(Result<T> result) => switch (result) {
  Ok<T>() => fail('expected an error'),
  Err<T>(:final error) => error.code,
};

List<FriendDuelTeamId> _teams(int count) => [
  for (var i = 0; i < count; i++) FriendDuelTeamId('t$i'),
];

const _a = FriendDuelTeamId('a');
const _b = FriendDuelTeamId('b');

FriendDuelTieSide _side(
  FriendDuelTeamId id,
  List<int> legs, {
  int exact = 0,
  int monthly = 0,
  int? seat,
}) => FriendDuelTieSide(
  teamId: id,
  legPoints: legs,
  exactCount: exact,
  monthlyPoints: monthly,
  seat: seat ?? (id == _a ? 0 : 1),
);

FriendDuelTieDecided _decided(
  FriendDuelTieSide first,
  FriendDuelTieSide second,
) {
  final outcome = _ok(FriendDuelTiePolicy.decide(first: first, second: second));
  return outcome as FriendDuelTieDecided;
}

void main() {
  group('stageCount', () {
    test('halves the teams up to the final', () {
      expect(
        [for (var n = 2; n <= 8; n++) FriendDuelTiePolicy.stageCount(n)],
        [1, 2, 2, 3, 3, 3, 3],
      );
    });
  });

  group('drawStage', () {
    test('seats every team once, with one bye for an odd number', () {
      for (var count = 2; count <= 8; count++) {
        final ties = _ok(
          FriendDuelTiePolicy.drawStage(
            teams: _teams(count),
            random: Random(count),
          ),
        );
        final seated = [
          for (final tie in ties) ...[tie.first, ?tie.second],
        ];
        expect(seated.toSet(), _teams(count).toSet());
        expect(seated, hasLength(count));
        expect(
          [for (final tie in ties) tie.place],
          [for (var i = 0; i < ties.length; i++) i],
        );
        expect(ties.where((tie) => tie.isBye), hasLength(count % 2));
        if (count.isOdd) {
          expect(ties.last.isBye, isTrue);
        }
      }
    });

    test('each team of a tie hosts one leg; a bye has no host', () {
      final ties = _ok(
        FriendDuelTiePolicy.drawStage(teams: _teams(5), random: Random(1)),
      );
      for (final tie in ties) {
        if (tie.isBye) {
          expect(tie.firstLegHost, isNull);
          expect(tie.secondLegHost, isNull);
        } else {
          expect(
            {tie.firstLegHost, tie.secondLegHost},
            {tie.first, tie.second},
          );
        }
      }
    });

    test('rejects one team, nine teams and a repeated team', () {
      for (final teams in [
        _teams(1),
        _teams(9),
        [_a, _a],
      ]) {
        expect(
          _code(FriendDuelTiePolicy.drawStage(teams: teams, random: Random(0))),
          'friend_duel.invalid_stage_teams',
        );
      }
    });
  });

  group('decide', () {
    test('the higher total of the two legs wins', () {
      final decided = _decided(_side(_a, [3, 1]), _side(_b, [2, 4]));
      expect(decided.winner, _b);
      expect(decided.decidedBy, FriendDuelTieDecidedBy.aggregate);
    });

    test('level legs ask for the extra time', () {
      expect(
        _ok(
          FriendDuelTiePolicy.decide(
            first: _side(_a, [3, 1]),
            second: _side(_b, [2, 2]),
          ),
        ),
        isA<FriendDuelTieNeedsExtraTime>(),
      );
    });

    test('the extra time decides before any tie-break', () {
      final decided = _decided(
        _side(_a, [2, 2, 1], exact: 9),
        _side(_b, [2, 2, 3]),
      );
      expect(decided.winner, _b);
      expect(decided.decidedBy, FriendDuelTieDecidedBy.extraTime);
    });

    test('tie-break: exact, then monthly points, then the lower seat', () {
      const legs = [2, 2, 2];
      final byExact = _decided(
        _side(_a, legs, exact: 1, monthly: 90),
        _side(_b, legs, exact: 2),
      );
      expect(byExact.winner, _b);
      final byMonthly = _decided(
        _side(_a, legs, monthly: 5),
        _side(_b, legs, monthly: 6),
      );
      expect(byMonthly.winner, _b);
      final bySeat = _decided(
        _side(_a, legs, seat: 4),
        _side(_b, legs, seat: 2),
      );
      expect(bySeat.winner, _b);
      expect(bySeat.decidedBy, FriendDuelTieDecidedBy.tiebreak);
    });

    test('rejects records that do not fit together', () {
      final bad = [
        (_side(_a, [1]), _side(_b, [1])),
        (_side(_a, [1, 1]), _side(_b, [1, 1, 1])),
        (_side(_a, [3, 1, 0]), _side(_b, [1, 1, 0])),
        (_side(_a, [1, -1]), _side(_b, [1, 1])),
        (_side(_a, [1, 1]), _side(_a, [1, 1], seat: 1)),
        (_side(_a, [1, 1]), _side(_b, [1, 1], seat: 0)),
      ];
      for (final (first, second) in bad) {
        expect(
          _code(FriendDuelTiePolicy.decide(first: first, second: second)),
          'friend_duel.invalid_tie',
        );
      }
    });
  });

  test('the stored codes are those of migration 0244', () {
    expect(
      [for (final kind in FriendDuelTieDecidedBy.values) kind.code],
      ['aggregate', 'extra_time', 'tiebreak', 'bye'],
    );
  });
}
