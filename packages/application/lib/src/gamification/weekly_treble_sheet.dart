import 'package:application/src/gamification/ports/weekly_treble_ports.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One filled slot as it stands.
final class TrebleSlotView {
  /// Creates the view.
  const TrebleSlotView({required this.pick, required this.state, this.fixture});

  /// What was confirmed.
  final TreblePick pick;

  /// Where it stands.
  final TrebleSlotState state;

  /// The picked fixture as it is now; null when it no longer exists.
  final TrebleFixture? fixture;
}

/// One player's filled slots of one week, judged at one instant.
final class TrebleSheet {
  /// Creates the sheet.
  const TrebleSheet(this.slots);

  /// The filled slots.
  final Map<TrebleSlot, TrebleSlotView> slots;

  /// The points of the week (`WeeklyTreblePolicy.pointsFor`).
  int get points => WeeklyTreblePolicy.pointsFor({
    for (final entry in slots.entries) entry.key: entry.value.state,
  });

  /// The teams the locked slots hold.
  Set<String> get heldTeams => {
    for (final view in slots.values)
      if (view.state != TrebleSlotState.reopened)
        ...WeeklyTreblePolicy.heldTeams(view.pick, view.fixture?.match),
  };

  /// Reads [userId]'s slots of [week] and judges them at [now].
  static Future<Result<TrebleSheet>> read({
    required TreblePickStore pickStore,
    required TrebleFixtureReader fixtureReader,
    required UserId userId,
    required WeekWindow week,
    required DateTime now,
  }) async {
    final picksResult = await pickStore.picksOf(userId: userId, week: week);
    if (picksResult is Err<List<TreblePick>>) {
      return Result.err(picksResult.error);
    }
    final picks = (picksResult as Ok<List<TreblePick>>).value;
    if (picks.isEmpty) {
      return const Result.ok(TrebleSheet(<TrebleSlot, TrebleSlotView>{}));
    }

    final fixturesResult = await fixtureReader.fixturesByRef([
      for (final pick in picks) pick.fixture,
    ]);
    if (fixturesResult is Err<List<TrebleFixture>>) {
      return Result.err(fixturesResult.error);
    }
    final fixtures = <FixtureRef, TrebleFixture>{
      for (final found in (fixturesResult as Ok<List<TrebleFixture>>).value)
        found.fixture: found,
    };

    final states = WeeklyTreblePolicy.statesOf([
      for (final pick in picks)
        (pick: pick, match: fixtures[pick.fixture]?.match),
    ], now);
    return Result.ok(
      TrebleSheet({
        for (final pick in picks)
          pick.slot: TrebleSlotView(
            pick: pick,
            state: states[pick.slot]!,
            fixture: fixtures[pick.fixture],
          ),
      }),
    );
  }
}
