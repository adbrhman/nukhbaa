import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c2
/// Read port: which fixtures of a set are settled for a set of players
/// (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// A fixture is settled by the definition the friend duel rooms already use
/// (`PostgresFriendDuelSheetReader`): it has a result, no score of it is still
/// pending, and every prediction a player of `players` made on it has a stored
/// score (the result is written before the scores). A fixture nobody of
/// `players` predicted is settled once it has a result and nothing pending.
///
/// The adapter only reads; it scores nothing and writes nothing. It decides
/// nothing either: when a day is read, cancelled or played is
/// `GroupDuelSchedulePolicy`'s.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class FixtureSettlementReader {
  /// The members of [fixtures] that are settled for [players]. An empty
  /// [fixtures] list yields an empty set, and so does an unknown fixture: it
  /// is simply not in the set.
  Future<Result<Set<FixtureRef>>> settledAmong({
    required List<FixtureRef> fixtures,
    required List<UserId> players,
  });
}
