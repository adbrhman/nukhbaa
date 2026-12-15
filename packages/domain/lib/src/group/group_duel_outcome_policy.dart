import 'package:shared/shared.dart';

// NKsqd08a
/// How one daily duel ended.
enum GroupDuelResult {
  /// The member listed first scored more.
  firstWins,

  /// The member listed second scored more.
  secondWins,

  /// Both scored the same.
  draw,
}

/// How a day of a `duels` group is decided and scored (owner's decisions of
/// 2026-12-15, docs/handoff/two-leg-duels-plan.md section 6b).
///
/// The player with more points that day wins; level points are a draw. A day
/// on which no match was settled is cancelled and counts for nobody. The
/// points are the ones the server reads (the same match points the daily
/// ranking uses); this is the comparison only.
abstract final class GroupDuelOutcomePolicy {
  /// League points for a win.
  static const int winPoints = 3;

  /// League points for a draw.
  static const int drawPoints = 1;

  /// League points for a loss.
  static const int lossPoints = 0;

  /// Compares the day's points of the two members.
  static Result<GroupDuelResult> decide({
    required int firstPoints,
    required int secondPoints,
  }) {
    if (firstPoints < 0 || secondPoints < 0) {
      return const Result.err(
        AppError.invariant(
          'group_duel.invalid_points',
          'Points of a day cannot be negative.',
        ),
      );
    }
    if (firstPoints == secondPoints) {
      return const Result.ok(GroupDuelResult.draw);
    }
    return Result.ok(
      firstPoints > secondPoints
          ? GroupDuelResult.firstWins
          : GroupDuelResult.secondWins,
    );
  }

  /// The league points a member takes from [result]; [first] says whether the
  /// member was listed first.
  static int leaguePoints(GroupDuelResult result, {required bool first}) =>
      switch (result) {
        GroupDuelResult.draw => drawPoints,
        GroupDuelResult.firstWins => first ? winPoints : lossPoints,
        GroupDuelResult.secondWins => first ? lossPoints : winPoints,
      };

  /// Whether the day counts at all: at least one match was settled in it.
  static bool dayCounts(int settledFixtures) => settledFixtures > 0;
}
