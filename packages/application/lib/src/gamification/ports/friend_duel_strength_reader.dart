/// Read port for how strong the players of a team room are before it starts
/// (docs/handoff/two-leg-duels-plan.md, section 3.d): their points in the
/// monthly ranking that is running now.
///
/// Not [FriendDuelMonthReader]: that one reads the month of a round, and a
/// room has no round before the owner approves it.
///
/// The Postgres adapter comes with tlg10b.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
library;

// NKtlg10a
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Reads the current monthly points of players.
abstract interface class FriendDuelStrengthReader {
  /// The points each of [players] has in the monthly ranking of the month
  /// running at [at] (UTC); a player with no place in it has `0` or no entry.
  ///
  /// No month running at [at] is `friend_duel.month_missing`, never a map of
  /// zeros: zeros would read as perfectly even teams.
  Future<Result<Map<UserId, int>>> currentPointsOf({
    required List<UserId> players,
    required DateTime at,
  });
}
