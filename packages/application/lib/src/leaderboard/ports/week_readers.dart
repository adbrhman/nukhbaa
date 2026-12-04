import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Read port: the fixtures that kick off inside a span of time, whatever
/// month each was scored in.
///
/// The adapter only reads (never scores, never writes). It returns what the
/// month's own totals reader counts: hidden fixtures and test fixtures are
/// left out, so a week can never count a match the monthly board would not.
abstract interface class WeekFixtureReader {
  /// The fixtures whose kickoff falls in [fromAt] (inclusive) to [toAt]
  /// (exclusive), both UTC. An empty span yields an empty list.
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  });
}

/// Read port: per-**player** sums of the stored fixture scores for a set of
/// fixtures -- one line per player, however many months' participants the
/// player has among them.
///
/// `FixtureTotalsReader` groups by participant, and a player has one
/// participant in every month, so a week across two months would list the
/// player twice. This port groups by `user_id` instead. The adapter only sums
/// what `ScoreFixture` already stored (Axioms 2/5): each line names the
/// latest month's participant for the name and picture, carries the player's
/// account age, and leaves out a suspended or hidden account exactly as the
/// monthly reader does.
abstract interface class WeekTotalsReader {
  /// The totals of every player scored on at least one of [fixtures]. An
  /// empty [fixtures] list yields an empty list.
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  );
}
