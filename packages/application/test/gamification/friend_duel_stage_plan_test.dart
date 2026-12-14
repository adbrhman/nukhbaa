import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

final class _Ids implements IdGenerator {
  int _next = 0;

  @override
  String newUuid() =>
      'aaaaaaaa-0000-4000-8000-${(++_next).toString().padLeft(12, '0')}';
}

const _teams = [
  FriendDuelTeamId('a'),
  FriendDuelTeamId('b'),
  FriendDuelTeamId('c'),
];

List<FriendDuelTie> _plan({int stage = 1, int firstRound = 1}) {
  final planned = planFriendDuelStage(
    stage: stage,
    teams: _teams,
    firstRound: firstRound,
    random: Random(7),
    ids: _Ids(),
  );
  return (planned as Ok<List<FriendDuelTie>>).value;
}

void main() {
  test('three teams make one two-leg tie and one bye', () {
    final ties = _plan(firstRound: 4);
    expect(ties, hasLength(2));
    final [tie, bye] = ties;
    expect([for (final leg in tie.legs) leg.roundNo], [4, 5]);
    expect(
      {for (final leg in tie.legs) leg.hostTeamId},
      {tie.firstTeamId, tie.secondTeamId},
    );
    expect(tie.winnerTeamId, isNull);
    expect(tie.decidedBy, isNull);
    expect(bye.secondTeamId, isNull);
    expect(bye.legs, isEmpty);
    expect(bye.winnerTeamId, bye.firstTeamId);
    expect(bye.decidedBy, FriendDuelTieDecidedBy.bye);
    expect(tie.id, isNot(bye.id));
  });

  test('stages and rounds start at 1', () {
    for (final (stage, round) in [(0, 1), (1, 0)]) {
      final planned = planFriendDuelStage(
        stage: stage,
        teams: _teams,
        firstRound: round,
        random: Random(7),
        ids: _Ids(),
      );
      expect(
        (planned as Err<List<FriendDuelTie>>).error.code,
        'friend_duel.invalid_stage',
      );
    }
  });

  test('a stage has winners only when all its ties are decided', () {
    final ties = _plan();
    expect(friendDuelStageWinners(ties, 1), isNull);
    expect(friendDuelStageWinners(ties, 2), isNull);
    final open = ties.first;
    final decided = [
      FriendDuelTie(
        id: open.id,
        stage: 1,
        place: 0,
        firstTeamId: open.firstTeamId,
        secondTeamId: open.secondTeamId,
        winnerTeamId: open.secondTeamId,
        decidedBy: FriendDuelTieDecidedBy.aggregate,
      ),
      ties.last,
    ];
    expect(friendDuelStageWinners(decided, 1), [
      open.secondTeamId,
      ties.last.firstTeamId,
    ]);
  });
}
