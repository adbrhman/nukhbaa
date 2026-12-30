import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One fixture as the weekly treble sees it.
final class TrebleFixture {
  /// Creates the fixture.
  const TrebleFixture({
    required this.fixture,
    required this.match,
    this.isTest = false,
  });

  /// The fixture.
  final FixtureRef fixture;

  /// Its teams, kickoff, hiding and result as they are now.
  final TrebleMatch match;

  /// Whether it is a test fixture (migration 0098): nobody picks it.
  final bool isTest;

  /// Whether a slot may be filled with it at [now].
  bool isPickableAt(DateTime now) =>
      !isTest &&
      match.hiddenAt == null &&
      match.homeGoals == null &&
      now.isBefore(match.kickoffAt);
}

/// Read port: fixtures for the weekly treble. Hidden and test fixtures are
/// returned too; the use-cases decide what they mean.
abstract interface class TrebleFixtureReader {
  /// The fixtures whose kickoff falls in [fromAt] (inclusive) to [toAt]
  /// (exclusive), both UTC.
  Future<Result<List<TrebleFixture>>> fixturesKickingOff({
    required DateTime fromAt,
    required DateTime toAt,
  });

  /// The named fixtures, wherever their kickoff is now. One that no longer
  /// exists is left out.
  Future<Result<List<TrebleFixture>>> fixturesByRef(List<FixtureRef> fixtures);
}

/// Storage port for the confirmed picks, at most one per player, week and
/// slot.
abstract interface class TreblePickStore {
  /// What [userId] has confirmed for [week].
  Future<Result<List<TreblePick>>> picksOf({
    required UserId userId,
    required WeekWindow week,
  });

  /// Stores [pick]. With [replacing] null the slot must be empty; otherwise
  /// the stored pick must still be [replacing]. Refuses with
  /// `treble.slot_locked` when neither holds, so two devices cannot both
  /// fill one slot.
  Future<Result<void>> save({
    required UserId userId,
    required WeekWindow week,
    required TreblePick pick,
    TreblePick? replacing,
  });
}

/// Whether new picks are taken: the owners' switch. Reading picks and points
/// never asks it.
///
/// A failed read counts as closed.
abstract interface class TrebleGate {
  /// Whether new picks are taken now.
  Future<Result<bool>> isOpen();
}
