import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _a = UserId('first-of-table');
const _b = UserId('second-of-table');

FriendDuelFinalist _side(
  UserId id, {
  int points = 0,
  int predicted = 0,
  int correct = 0,
  int? rank,
}) => FriendDuelFinalist(
  userId: id,
  finalPoints: points,
  finalPredicted: predicted,
  roomCorrect: correct,
  monthlyRank: rank,
);

FriendDuelFinalDecision _decide(
  FriendDuelFinalist first,
  FriendDuelFinalist second,
) => switch (FriendDuelFinal.decide(first: first, second: second)) {
  Ok<FriendDuelFinalDecision>(:final value) => value,
  Err<FriendDuelFinalDecision>(:final error) => fail(
    'unexpected error: ${error.code}',
  ),
};

String _code(FriendDuelFinalist first, FriendDuelFinalist second) =>
    switch (FriendDuelFinal.decide(first: first, second: second)) {
      Ok<FriendDuelFinalDecision>() => fail('expected an error'),
      Err<FriendDuelFinalDecision>(:final error) => error.code,
    };

void expectDecision(
  FriendDuelFinalDecision decision,
  UserId winner,
  FriendDuelFinalOutcome outcome, {
  bool bothAbsent = false,
}) {
  expect(decision.winner, winner);
  expect(decision.outcome, outcome);
  expect(decision.bothAbsent, bothAbsent);
}

void main() {
  test('the finalist who predicted beats the one who did not', () {
    expectDecision(
      _decide(_side(_a, correct: 40, rank: 1), _side(_b, predicted: 1)),
      _b,
      FriendDuelFinalOutcome.walkover,
    );
    expectDecision(
      _decide(_side(_a, predicted: 3), _side(_b, correct: 40)),
      _a,
      FriendDuelFinalOutcome.walkover,
    );
  });

  test('then the points of the final', () {
    expectDecision(
      _decide(
        _side(_a, points: 4, predicted: 3, correct: 50, rank: 1),
        _side(_b, points: 7, predicted: 3, correct: 10),
      ),
      _b,
      FriendDuelFinalOutcome.points,
    );
  });

  test('level on points: more right results over the room', () {
    expectDecision(
      _decide(
        _side(_a, points: 5, predicted: 3, correct: 30, rank: 1),
        _side(_b, points: 5, predicted: 3, correct: 31, rank: 90),
      ),
      _b,
      FriendDuelFinalOutcome.correct,
    );
  });

  test('then the better monthly place, a place before none', () {
    expectDecision(
      _decide(
        _side(_a, points: 5, predicted: 3, correct: 30, rank: 12),
        _side(_b, points: 5, predicted: 3, correct: 30, rank: 7),
      ),
      _b,
      FriendDuelFinalOutcome.monthly,
    );
    expectDecision(
      _decide(
        _side(_a, points: 5, predicted: 3, correct: 30),
        _side(_b, points: 5, predicted: 3, correct: 30, rank: 400),
      ),
      _b,
      FriendDuelFinalOutcome.monthly,
    );
    expectDecision(
      _decide(
        _side(_a, points: 5, predicted: 3, correct: 30, rank: 400),
        _side(_b, points: 5, predicted: 3, correct: 30),
      ),
      _a,
      FriendDuelFinalOutcome.monthly,
    );
  });

  test('last: the first of the table', () {
    expectDecision(
      _decide(
        _side(_a, points: 5, predicted: 3, correct: 30, rank: 9),
        _side(_b, points: 5, predicted: 3, correct: 30, rank: 9),
      ),
      _a,
      FriendDuelFinalOutcome.table,
    );
    expectDecision(
      _decide(
        _side(_a, points: 5, predicted: 3, correct: 30),
        _side(_b, points: 5, predicted: 3, correct: 30),
      ),
      _a,
      FriendDuelFinalOutcome.table,
    );
  });

  test('both absent: decided from the right results, always a champion', () {
    expectDecision(
      _decide(_side(_a, correct: 20, rank: 1), _side(_b, correct: 21)),
      _b,
      FriendDuelFinalOutcome.correct,
      bothAbsent: true,
    );
    expectDecision(
      _decide(_side(_a, correct: 20, rank: 3), _side(_b, correct: 20, rank: 2)),
      _b,
      FriendDuelFinalOutcome.monthly,
      bothAbsent: true,
    );
    expectDecision(
      _decide(_side(_a, correct: 20), _side(_b, correct: 20)),
      _a,
      FriendDuelFinalOutcome.table,
      bothAbsent: true,
    );
  });

  test('refuses an inconsistent pair', () {
    expect(_code(_side(_a), _side(_a)), 'friend_duel.final_same_player');
    expect(
      _code(_side(_a, points: 3), _side(_b)),
      'friend_duel.final_invalid_record',
    );
    expect(
      _code(_side(_a, predicted: 1, rank: 0), _side(_b)),
      'friend_duel.final_invalid_record',
    );
    expect(
      _code(_side(_a, correct: -1), _side(_b)),
      'friend_duel.final_invalid_record',
    );
  });
}
