import 'dart:math';

import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/ports/friend_duel_tie_store.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Draws the stage [stage] of a knockout from [teams] and lays out its legs:
/// leg 1 in the room round [firstRound], leg 2 in the round after it. A bye
/// is born decided and has no legs. Nothing is written.
Result<List<FriendDuelTie>> planFriendDuelStage({
  required int stage,
  required List<FriendDuelTeamId> teams,
  required int firstRound,
  required Random random,
  required IdGenerator ids,
}) {
  if (stage < 1 || firstRound < 1) {
    return const Result.err(
      AppError.invariant(
        'friend_duel.invalid_stage',
        'Stages and rounds are numbered from 1.',
      ),
    );
  }
  final drawn = FriendDuelTiePolicy.drawStage(teams: teams, random: random);
  if (drawn is Err<List<FriendDuelTieDraw>>) {
    return Result.err(drawn.error);
  }
  final ties = <FriendDuelTie>[];
  for (final draw in (drawn as Ok<List<FriendDuelTieDraw>>).value) {
    final id = FriendDuelTieId.tryParse(ids.newUuid());
    if (id is Err<FriendDuelTieId>) {
      return Result.err(id.error);
    }
    ties.add(
      FriendDuelTie(
        id: (id as Ok<FriendDuelTieId>).value,
        stage: stage,
        place: draw.place,
        firstTeamId: draw.first,
        secondTeamId: draw.second,
        winnerTeamId: draw.isBye ? draw.first : null,
        decidedBy: draw.isBye ? FriendDuelTieDecidedBy.bye : null,
        legs: draw.isBye
            ? const <FriendDuelTieLeg>[]
            : List<FriendDuelTieLeg>.unmodifiable([
                FriendDuelTieLeg(
                  legNo: 1,
                  roundNo: firstRound,
                  hostTeamId: draw.firstLegHost,
                ),
                FriendDuelTieLeg(
                  legNo: 2,
                  roundNo: firstRound + 1,
                  hostTeamId: draw.secondLegHost,
                ),
              ]),
      ),
    );
  }
  return Result.ok(List<FriendDuelTie>.unmodifiable(ties));
}

/// The teams that go through the stage [stage] of [ties], by place; null
/// while the stage has no tie or one of its ties is open.
List<FriendDuelTeamId>? friendDuelStageWinners(
  List<FriendDuelTie> ties,
  int stage,
) {
  final played = [
    for (final tie in ties)
      if (tie.stage == stage) tie,
  ]..sort((a, b) => a.place.compareTo(b.place));
  if (played.isEmpty || played.any((tie) => tie.winnerTeamId == null)) {
    return null;
  }
  return List<FriendDuelTeamId>.unmodifiable([
    for (final tie in played) tie.winnerTeamId!,
  ]);
}
