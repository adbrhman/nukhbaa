/// Read port for what the players of a team room have in the monthly ranking
/// (docs/handoff/two-leg-duels-plan.md, section 3, the extra time and the
/// tie-break: the second step of the tie-break of a tie that is still level
/// after its extra time).
///
/// The Postgres adapter comes with tlg05.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
library;

// NKtlg04b
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Reads the points of players in the monthly ranking.
abstract interface class FriendDuelMonthReader {
  /// The points each of [players] has in the monthly ranking of the month in
  /// which the round [roundNo] of the room [duel] is played; a player with
  /// no place in it has `0`. One entry per player, in any order.
  Future<Result<Map<UserId, int>>> monthlyPointsOf({
    required FriendDuel duel,
    required List<UserId> players,
    required int roundNo,
  });
}
