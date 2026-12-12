import 'package:application/src/gamification/ports/h2h_round_fixture_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Read port for the fixtures of one round of a friend duel room and the
/// picks of its players on them (docs/handoff/friends-duels-plan.md, fdl26b).
///
/// Backed by `PostgresFriendDuelPickReader` (fdl26b2). It reads; it decides
/// nothing and scores nothing. Round `round` of a room is the one the
/// `FriendDuelSheetReader` maps: the n-th public round that counts for the
/// room, the final being `size`. A locked round's fixtures are its frozen
/// list; an unlocked round's are the visible, non-test fixtures of its day as
/// they stand now. A fixture that left the round's day, was hidden or is a
/// test fixture is returned with [H2hRoundFixture.counted] false. A round
/// that does not exist yet has no fixture.
///
/// **The opponent's pick is the server's to withhold.** The adapter returns
/// the pick of [reader] always, and the pick of [opponent] only for a
/// fixture whose kickoff is at or before `nowUtc` (the server clock the
/// caller passes); a fixture with no kickoff withholds it, and so does a
/// null [opponent]. The use-case checks the same rule again before anything
/// leaves it.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class FriendDuelPickReader {
  /// The fixtures of round [round] of the approved room [duel], by kickoff,
  /// with the picks of [reader] and, for fixtures already kicked off at
  /// [nowUtc], of [opponent].
  Future<Result<List<H2hRoundFixture>>> fixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required UserId? opponent,
    required DateTime nowUtc,
  });
}
