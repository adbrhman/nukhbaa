import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Read port for what the players of a friend duel room did in its rounds
/// (docs/handoff/friends-duels-plan.md, fdl10).
///
/// Backed by `PostgresFriendDuelSheetReader` (fdl13). It reads and sums; it
/// decides nothing: the table, the opponents and the final are the
/// use-case's. A round's points are the stored fixture scores (the double
/// included) over its frozen fixtures, as `H2hSheetReader` sums them for a
/// head-to-head group, so a corrected result moves a round until it is
/// settled.
///
/// The rooms play on the rounds of the public head-to-head league
/// (`h2h_rounds`, the plan's section 1). The reader maps them: round `n` of
/// a room is the n-th public round that counts for it, from the first one
/// whose first kickoff came after the room was approved, skipping the rounds
/// the room spent suspended and the rounds that count for nobody (no fixture
/// left). A room of `size` players has `size - 1` rounds and then the final,
/// numbered `size`. A round that does not exist yet (the league has not
/// approved the public round for it) is simply absent.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class FriendDuelSheetReader {
  /// The seats of the approved room [duel], its rounds so far and what each
  /// player did in them.
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel);

  /// What each of [players] brings to the final of the approved room [duel]
  /// (`FriendDuelFinal.decide`): the points and predictions on the fixtures
  /// of the final's round, the right results over the whole room, and the
  /// place in the monthly ranking of the final's month. One entry per
  /// player, in any order.
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  });
}

/// An approved room's seats and rounds.
final class FriendDuelSheet {
  /// Creates a sheet.
  const FriendDuelSheet({
    required this.members,
    required this.rounds,
    required this.lockedRounds,
    required this.settledRounds,
    required this.scores,
    this.turns = const <int>[],
    this.firstKickoffs = const <int, DateTime>{},
    this.fixtureCounts = const <int, int>{},
  });

  /// The seats: every player of the room once, `slot` from `0` to
  /// `size - 1`, `joinedAt` the time the player took the seat in the room.
  /// Empty for a team room (tmd08): its seats belong to the teams, read
  /// through `FriendDuelTeamStore`.
  final List<H2hMember> members;

  /// The room's rounds that exist so far, `number` from `1` (the final is
  /// `size`), `day` the Riyadh day of the public round they are played on.
  final List<H2hRoundRef> rounds;

  /// Numbers of the rounds whose fixture list is frozen: they have started
  /// to count.
  final Set<int> lockedRounds;

  /// Numbers of the locked rounds whose every fixture is scored.
  final Set<int> settledRounds;

  /// What each player did in each locked round. A player missing from a
  /// round did not play it.
  final List<H2hRoundScore> scores;

  /// The room's secret order of the circle's turns
  /// (`FriendDuelPolicy.drawTurns`, migration 0236); empty, the rounds take
  /// them in order.
  final List<int> turns;

  /// When the first fixture that counts kicks off, keyed by the number of a
  /// locked round that has one (UTC). From then on the round's opponents are
  /// named (the plan's section 1).
  final Map<int, DateTime> firstKickoffs;

  /// How many fixtures count in each round of [rounds], keyed by its number:
  /// the frozen list of a locked round, the day's schedule of one not locked
  /// yet.
  final Map<int, int> fixtureCounts;
}
