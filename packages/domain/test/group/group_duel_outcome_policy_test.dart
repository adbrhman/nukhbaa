import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08a
GroupDuelResult _decide(int first, int second) {
  final result = GroupDuelOutcomePolicy.decide(
    firstPoints: first,
    secondPoints: second,
  );
  return switch (result) {
    Ok<GroupDuelResult>(:final value) => value,
    Err<GroupDuelResult>(:final error) => fail(
      'unexpected error: ${error.code}',
    ),
  };
}

void main() {
  test('more points win, level points draw', () {
    expect(_decide(9, 4), GroupDuelResult.firstWins);
    expect(_decide(4, 9), GroupDuelResult.secondWins);
    expect(_decide(6, 6), GroupDuelResult.draw);
    expect(_decide(0, 0), GroupDuelResult.draw);
  });

  test('negative points are refused', () {
    final result = GroupDuelOutcomePolicy.decide(
      firstPoints: -1,
      secondPoints: 3,
    );
    expect(
      result,
      isA<Err<GroupDuelResult>>().having(
        (err) => err.error.code,
        'code',
        'group_duel.invalid_points',
      ),
    );
  });

  test('a win is 3, a draw 1, a loss 0', () {
    expect(
      GroupDuelOutcomePolicy.leaguePoints(
        GroupDuelResult.firstWins,
        first: true,
      ),
      3,
    );
    expect(
      GroupDuelOutcomePolicy.leaguePoints(
        GroupDuelResult.firstWins,
        first: false,
      ),
      0,
    );
    expect(
      GroupDuelOutcomePolicy.leaguePoints(
        GroupDuelResult.secondWins,
        first: false,
      ),
      3,
    );
    expect(
      GroupDuelOutcomePolicy.leaguePoints(GroupDuelResult.draw, first: true),
      1,
    );
    expect(
      GroupDuelOutcomePolicy.leaguePoints(GroupDuelResult.draw, first: false),
      1,
    );
  });

  test('a day with no settled match counts for nobody', () {
    expect(GroupDuelOutcomePolicy.dayCounts(0), isFalse);
    expect(GroupDuelOutcomePolicy.dayCounts(1), isTrue);
    expect(GroupDuelOutcomePolicy.dayCounts(8), isTrue);
  });
}
