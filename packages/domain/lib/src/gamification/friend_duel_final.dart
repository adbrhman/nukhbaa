import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

/// What one finalist of a friend duel room brings to the final's decision.
final class FriendDuelFinalist {
  /// Creates a finalist.
  const FriendDuelFinalist({
    required this.userId,
    required this.finalPoints,
    required this.finalPredicted,
    required this.roomCorrect,
    required this.monthlyRank,
  });

  /// The player.
  final UserId userId;

  /// Prediction points on the fixtures of the final's round.
  final int finalPoints;

  /// Predictions made on the fixtures of the final's round.
  final int finalPredicted;

  /// Right results over the whole room, its rounds and the final: the right
  /// outcome, an exact scoreline counting as one.
  final int roomCorrect;

  /// 1-based place in the monthly ranking of the final's month; null when
  /// the player has no place in it.
  final int? monthlyRank;

  /// Whether the player predicted at least one fixture of the final.
  bool get present => finalPredicted > 0;
}

/// Why the final went the way it did, in the order the rules are read.
enum FriendDuelFinalOutcome {
  /// Only the winner predicted the final.
  walkover,

  /// More points in the final.
  points,

  /// Level, or both absent: more right results over the room.
  correct,

  /// Still level: the better place in the month's ranking.
  monthly,

  /// Still level: the first place of the room's table.
  table,
}

/// The decision of a friend duel room's final.
final class FriendDuelFinalDecision {
  /// Creates a decision.
  const FriendDuelFinalDecision({
    required this.winner,
    required this.outcome,
    required this.bothAbsent,
  });

  /// The champion of the room. A room always has one.
  final UserId winner;

  /// Which rule decided it.
  final FriendDuelFinalOutcome outcome;

  /// Whether neither finalist predicted the final.
  final bool bothAbsent;
}

/// The rules of a friend duel room's final (owner decision 2026-12-10,
/// docs/handoff/friends-duels-plan.md, section 10).
///
/// The first of the room's table meets the second. In order: the finalist
/// who predicted the final beats the one who did not; then the final's
/// points; then right results over the whole room; then the better place in
/// the monthly ranking of the final's month (a place beats no place); then
/// the first of the table. When neither predicted the final, the decision
/// starts at the right results, so a room always has a champion (unlike the
/// Elite Cup, where both absent sides lose).
abstract final class FriendDuelFinal {
  /// Decides the final between [first], the first of the room's table, and
  /// [second], the second.
  static Result<FriendDuelFinalDecision> decide({
    required FriendDuelFinalist first,
    required FriendDuelFinalist second,
  }) {
    if (first.userId == second.userId) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.final_same_player',
          'The final is played by two different players.',
        ),
      );
    }
    if (!_isValid(first) || !_isValid(second)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.final_invalid_record',
          'A finalist record is not consistent.',
        ),
      );
    }
    final bothAbsent = !first.present && !second.present;
    FriendDuelFinalDecision decided(
      FriendDuelFinalist winner,
      FriendDuelFinalOutcome outcome,
    ) => FriendDuelFinalDecision(
      winner: winner.userId,
      outcome: outcome,
      bothAbsent: bothAbsent,
    );

    if (first.present != second.present) {
      return Result.ok(
        decided(
          first.present ? first : second,
          FriendDuelFinalOutcome.walkover,
        ),
      );
    }
    if (!bothAbsent && first.finalPoints != second.finalPoints) {
      return Result.ok(
        decided(
          first.finalPoints > second.finalPoints ? first : second,
          FriendDuelFinalOutcome.points,
        ),
      );
    }
    if (first.roomCorrect != second.roomCorrect) {
      return Result.ok(
        decided(
          first.roomCorrect > second.roomCorrect ? first : second,
          FriendDuelFinalOutcome.correct,
        ),
      );
    }
    final monthly = _compareRank(first.monthlyRank, second.monthlyRank);
    if (monthly != 0) {
      return Result.ok(
        decided(monthly < 0 ? first : second, FriendDuelFinalOutcome.monthly),
      );
    }
    return Result.ok(decided(first, FriendDuelFinalOutcome.table));
  }

  static bool _isValid(FriendDuelFinalist finalist) {
    final rank = finalist.monthlyRank;
    return finalist.finalPoints >= 0 &&
        finalist.finalPredicted >= 0 &&
        finalist.roomCorrect >= 0 &&
        (finalist.present || finalist.finalPoints == 0) &&
        (rank == null || rank >= 1);
  }

  /// Negative when [a] is the better place: a lower number, and any place
  /// before none.
  static int _compareRank(int? a, int? b) {
    if (a == b) {
      return 0;
    }
    if (a == null) {
      return 1;
    }
    if (b == null) {
      return -1;
    }
    return a.compareTo(b);
  }
}
