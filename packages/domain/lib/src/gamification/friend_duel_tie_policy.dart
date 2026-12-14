import 'dart:math';

import 'package:domain/src/gamification/friend_duel_team.dart';
import 'package:domain/src/gamification/friend_duel_team_policy.dart';
import 'package:shared/shared.dart';

/// One tie of a stage as it is drawn: two teams and the host of leg 1, or one
/// team with a bye.
final class FriendDuelTieDraw {
  /// Creates a drawn tie.
  const FriendDuelTieDraw({
    required this.place,
    required this.first,
    required this.second,
    required this.firstLegHost,
  });

  /// 0-based place of the tie inside its stage.
  final int place;

  /// The first team of the tie.
  final FriendDuelTeamId first;

  /// The second team; null for a bye.
  final FriendDuelTeamId? second;

  /// The host of leg 1; null for a bye.
  final FriendDuelTeamId? firstLegHost;

  /// Whether [first] goes through without playing.
  bool get isBye => second == null;

  /// The host of leg 2, the other team; null for a bye.
  FriendDuelTeamId? get secondLegHost =>
      isBye ? null : (firstLegHost == first ? second : first);
}

/// What one team brings to the decision of a tie.
final class FriendDuelTieSide {
  /// Creates a side.
  const FriendDuelTieSide({
    required this.teamId,
    required this.legPoints,
    required this.exactCount,
    required this.monthlyPoints,
    required this.seat,
  });

  /// The team.
  final FriendDuelTeamId teamId;

  /// The team's points in each settled leg, in order: two legs, and a third
  /// for the extra time.
  final List<int> legPoints;

  /// The team's exact scorelines over every leg played.
  final int exactCount;

  /// The points of the team's players in the month's ranking, added up.
  final int monthlyPoints;

  /// The team's 0-based seat in the room's draw.
  final int seat;
}

/// How a tie was decided. [code] is the stored value of
/// `friend_duel_ties.decided_by` (migration 0244).
enum FriendDuelTieDecidedBy {
  /// The two legs differ.
  aggregate('aggregate'),

  /// Level after two legs, the extra time differs.
  extraTime('extra_time'),

  /// Still level after the extra time.
  tiebreak('tiebreak'),

  /// No opponent.
  bye('bye');

  const FriendDuelTieDecidedBy(this.code);

  /// The stored value.
  final String code;
}

/// Where a tie with two settled legs stands.
sealed class FriendDuelTieOutcome {
  const FriendDuelTieOutcome();
}

/// The two legs are level: a third round is played.
final class FriendDuelTieNeedsExtraTime extends FriendDuelTieOutcome {
  /// Creates the outcome.
  const FriendDuelTieNeedsExtraTime();
}

/// The tie has its winner.
final class FriendDuelTieDecided extends FriendDuelTieOutcome {
  /// Creates the outcome.
  const FriendDuelTieDecided({required this.winner, required this.decidedBy});

  /// The team that goes through.
  final FriendDuelTeamId winner;

  /// Which rule decided it.
  final FriendDuelTieDecidedBy decidedBy;
}

/// The rules of the two-leg knockout of a team room (owner's decisions of
/// 2026-12-14, docs/handoff/two-leg-duels-plan.md sections 1 and 3).
///
/// Pure data and arithmetic: the caller hands in the teams, the stored points
/// and the source of randomness, and keeps what was drawn.
abstract final class FriendDuelTiePolicy {
  /// Stages of a knockout of [teamCount] teams, the final included.
  static int stageCount(int teamCount) => (teamCount - 1).bitLength;

  /// The draw of one stage: [teams] (every team at stage 1, the winners of
  /// the stage before after it) shuffled by [random] into pairs, with the
  /// host of leg 1 drawn for each. The odd team out takes a bye, in the last
  /// place. Drawn once: the caller stores it.
  static Result<List<FriendDuelTieDraw>> drawStage({
    required List<FriendDuelTeamId> teams,
    required Random random,
  }) {
    if (teams.length < FriendDuelTeamPolicy.minTeams ||
        teams.length > FriendDuelTeamPolicy.maxTeams ||
        teams.toSet().length != teams.length) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.invalid_stage_teams',
          'A stage is drawn from 2 to 8 different teams.',
        ),
      );
    }
    final shuffled = List<FriendDuelTeamId>.of(teams)..shuffle(random);
    final ties = <FriendDuelTieDraw>[];
    for (var i = 0; i + 1 < shuffled.length; i += 2) {
      final first = shuffled[i];
      final second = shuffled[i + 1];
      ties.add(
        FriendDuelTieDraw(
          place: ties.length,
          first: first,
          second: second,
          firstLegHost: random.nextBool() ? first : second,
        ),
      );
    }
    if (shuffled.length.isOdd) {
      ties.add(
        FriendDuelTieDraw(
          place: ties.length,
          first: shuffled.last,
          second: null,
          firstLegHost: null,
        ),
      );
    }
    return Result.ok(List<FriendDuelTieDraw>.unmodifiable(ties));
  }

  /// Where the tie of [first] and [second] stands.
  ///
  /// In order: the total of the two legs; if level, the extra time; if still
  /// level, more exact scorelines, then more monthly points, then the lower
  /// seat.
  static Result<FriendDuelTieOutcome> decide({
    required FriendDuelTieSide first,
    required FriendDuelTieSide second,
  }) {
    final legs = first.legPoints.length;
    if (first.teamId == second.teamId ||
        first.seat == second.seat ||
        legs != second.legPoints.length ||
        legs < 2 ||
        legs > 3 ||
        !_isValid(first) ||
        !_isValid(second)) {
      return const Result.err(_invalidTie);
    }

    final firstTwo = first.legPoints[0] + first.legPoints[1];
    final secondTwo = second.legPoints[0] + second.legPoints[1];
    if (firstTwo != secondTwo) {
      // An extra time exists only when the two legs are level.
      if (legs == 3) {
        return const Result.err(_invalidTie);
      }
      return Result.ok(
        FriendDuelTieDecided(
          winner: firstTwo > secondTwo ? first.teamId : second.teamId,
          decidedBy: FriendDuelTieDecidedBy.aggregate,
        ),
      );
    }
    if (legs == 2) {
      return const Result.ok(FriendDuelTieNeedsExtraTime());
    }

    final firstExtra = first.legPoints[2];
    final secondExtra = second.legPoints[2];
    if (firstExtra != secondExtra) {
      return Result.ok(
        FriendDuelTieDecided(
          winner: firstExtra > secondExtra ? first.teamId : second.teamId,
          decidedBy: FriendDuelTieDecidedBy.extraTime,
        ),
      );
    }

    final bool firstWins;
    if (first.exactCount != second.exactCount) {
      firstWins = first.exactCount > second.exactCount;
    } else if (first.monthlyPoints != second.monthlyPoints) {
      firstWins = first.monthlyPoints > second.monthlyPoints;
    } else {
      firstWins = first.seat < second.seat;
    }
    return Result.ok(
      FriendDuelTieDecided(
        winner: firstWins ? first.teamId : second.teamId,
        decidedBy: FriendDuelTieDecidedBy.tiebreak,
      ),
    );
  }

  static bool _isValid(FriendDuelTieSide side) =>
      side.legPoints.every((points) => points >= 0) &&
      side.exactCount >= 0 &&
      side.monthlyPoints >= 0 &&
      side.seat >= 0;

  static const AppError _invalidTie = AppError.invariant(
    'friend_duel.invalid_tie',
    'The record of the tie is not consistent.',
  );
}
