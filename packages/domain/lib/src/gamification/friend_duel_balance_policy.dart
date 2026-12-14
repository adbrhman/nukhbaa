import 'package:domain/src/gamification/friend_duel_team.dart';
import 'package:domain/src/gamification/friend_duel_team_policy.dart';
import 'package:shared/shared.dart';

/// How even the teams of a room are.
final class FriendDuelBalance {
  /// Creates a balance.
  const FriendDuelBalance({
    required this.percent,
    required this.weakest,
    required this.strongest,
  });

  /// The weakest team's strength as a whole percentage of the strongest's,
  /// rounded down: 0 to 100.
  final int percent;

  /// The team of the least strength.
  final FriendDuelTeamId weakest;

  /// The team of the most strength.
  final FriendDuelTeamId strongest;

  /// Whether the gap is wide enough to warn about, and to ask for an explicit
  /// confirmation before the competition starts.
  bool get isUnbalanced => percent < FriendDuelBalancePolicy.minPercent;
}

/// The team balance of a team room (owner's decisions of 2026-12-14,
/// docs/handoff/two-leg-duels-plan.md sections 1 and 3.d).
///
/// A team's strength is the average of its players' points in the current
/// month's ranking. The server reads those points; this is the arithmetic
/// only.
abstract final class FriendDuelBalancePolicy {
  /// The lowest percentage that is balanced: a gap above 20% is not.
  static const int minPercent = 80;

  /// The balance of the teams, each given the month points of its players (a
  /// player with no place in the ranking brings 0).
  ///
  /// Teams with no points at all are level (100). Between equal strengths the
  /// team listed first is the one named.
  static Result<FriendDuelBalance> assess(
    Map<FriendDuelTeamId, List<int>> memberPoints,
  ) {
    if (memberPoints.length < FriendDuelTeamPolicy.minTeams ||
        memberPoints.length > FriendDuelTeamPolicy.maxTeams ||
        memberPoints.values.any(
          (points) => points.isEmpty || points.any((value) => value < 0),
        )) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.invalid_balance',
          'Balance needs 2 to 8 teams, each with its players.',
        ),
      );
    }

    // Averages are compared by cross-multiplying, so nothing is rounded
    // before the final percentage.
    final strengths = [
      for (final MapEntry(key: teamId, value: points) in memberPoints.entries)
        (
          teamId: teamId,
          total: points.fold(0, (sum, value) => sum + value),
          players: points.length,
        ),
    ];
    var weakest = strengths.first;
    var strongest = strengths.first;
    for (final team in strengths.skip(1)) {
      if (team.total * weakest.players < weakest.total * team.players) {
        weakest = team;
      }
      if (team.total * strongest.players > strongest.total * team.players) {
        strongest = team;
      }
    }

    return Result.ok(
      FriendDuelBalance(
        percent: strongest.total == 0
            ? 100
            : (100 * weakest.total * strongest.players) ~/
                  (strongest.total * weakest.players),
        weakest: weakest.teamId,
        strongest: strongest.teamId,
      ),
    );
  }

  /// Whether the competition may start: an unbalanced room only when the gap
  /// was [confirmed] explicitly.
  static Result<void> checkStart({
    required FriendDuelBalance balance,
    required bool confirmed,
  }) {
    if (balance.isUnbalanced && !confirmed) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.unbalanced_not_confirmed',
          'The teams are unbalanced: the start has to be confirmed.',
        ),
      );
    }
    return const Result.ok(null);
  }
}
