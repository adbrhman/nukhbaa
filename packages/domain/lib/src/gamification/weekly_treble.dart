import 'package:domain/src/competition/fixture_ref.dart';
import 'package:domain/src/leaderboard/week_window.dart';

/// The three slots of the weekly treble. A player fills each one once a week.
enum TrebleSlot {
  /// The picked team wins.
  winner('winner'),

  /// The picked team concedes nothing.
  cleanSheet('clean_sheet'),

  /// The picked match ends with three goals or more.
  threeGoals('three_goals');

  const TrebleSlot(this.wireName);

  /// The value stored and sent on the wire.
  final String wireName;
}

/// Where one confirmed slot stands.
enum TrebleSlotState {
  /// Locked, with no result yet.
  pending,

  /// Locked, and the slot's condition came true.
  hit,

  /// Locked, and the slot's condition failed.
  miss,

  /// Confirmed at or after the kickoff as it is now known: never counts.
  late,

  /// The slot is empty again: the match was not played when picked for, or
  /// its team was taken meanwhile. The player may pick again.
  reopened,
}

/// What a player confirmed in one slot.
final class TreblePick {
  /// Creates a confirmed pick.
  const TreblePick({
    required this.slot,
    required this.fixture,
    required this.kickoffAtPick,
    required this.confirmedAt,
    this.teamKey,
  }) : assert(
         (slot == TrebleSlot.threeGoals) == (teamKey == null),
         'Only the three-goals slot is picked without a team',
       );

  /// The slot it fills.
  final TrebleSlot slot;

  /// The picked match.
  final FixtureRef fixture;

  /// The match's kickoff as it was when the pick was confirmed.
  final DateTime kickoffAtPick;

  /// When the player confirmed it.
  final DateTime confirmedAt;

  /// The picked team (`competition.team_name_key`); null for
  /// [TrebleSlot.threeGoals].
  final String? teamKey;
}

/// The picked match as it is now.
final class TrebleMatch {
  /// Creates the current state of a match. [homeGoals] and [awayGoals] are
  /// both null until a result is recorded.
  const TrebleMatch({
    required this.homeTeamKey,
    required this.awayTeamKey,
    required this.kickoffAt,
    this.hiddenAt,
    this.homeGoals,
    this.awayGoals,
  }) : assert(
         (homeGoals == null) == (awayGoals == null),
         'A result has both sides or neither',
       );

  /// The home side's `competition.team_name_key`.
  final String homeTeamKey;

  /// The away side's `competition.team_name_key`.
  final String awayTeamKey;

  /// The kickoff as it is now.
  final DateTime kickoffAt;

  /// When an admin hid the match; null while it shows.
  final DateTime? hiddenAt;

  /// The recorded home goals.
  final int? homeGoals;

  /// The recorded away goals.
  final int? awayGoals;
}

/// The owner's rules for the weekly treble
/// (docs/handoff/weekly-treble-plan.md).
abstract final class WeeklyTreblePolicy {
  /// What three hits out of three are worth. Anything less is worth nothing,
  /// and the daily double never touches it.
  static const int points = 3;

  /// The goals a match needs for [TrebleSlot.threeGoals].
  static const int goalsNeeded = 3;

  /// The first week the treble is played: Monday 2027-01-11 in Riyadh.
  // NKtrbd1
  static final WeekWindow firstWeek = WeekWindow.containing(
    DateTime.utc(2027, 1, 11, 12),
  );

  /// Where [pick] stands against [match] at [now], on its own.
  /// [statesOf] also applies the no-repeated-team rule across the slots.
  static TrebleSlotState stateOf(
    TreblePick pick,
    TrebleMatch match,
    DateTime now,
  ) {
    if (!pick.confirmedAt.isBefore(match.kickoffAt)) {
      return TrebleSlotState.late;
    }
    // A match moved to another week never counts for the picked one, even
    // once it has been played.
    if (WeekWindow.containing(match.kickoffAt) !=
        WeekWindow.containing(pick.kickoffAtPick)) {
      return TrebleSlotState.reopened;
    }
    final int? home = match.homeGoals;
    final int? away = match.awayGoals;
    if (home != null && away != null) {
      return _holds(pick, match, home, away)
          ? TrebleSlotState.hit
          : TrebleSlotState.miss;
    }
    final DateTime? hiddenAt = match.hiddenAt;
    if (hiddenAt != null && hiddenAt.isBefore(match.kickoffAt)) {
      return TrebleSlotState.reopened;
    }
    // Postponed inside the week: open only until the new kickoff, so a pick
    // is never taken back from a match that is being played.
    final bool postponed = _riyadhDay(
      match.kickoffAt,
    ).isAfter(_riyadhDay(pick.kickoffAtPick));
    return postponed && now.isBefore(match.kickoffAt)
        ? TrebleSlotState.reopened
        : TrebleSlotState.pending;
  }

  /// The state of every filled slot of one player's week. A null match (no
  /// longer found) stays locked. A slot whose team a later pick has taken is
  /// open again, so a team is never held twice.
  static Map<TrebleSlot, TrebleSlotState> statesOf(
    Iterable<({TreblePick pick, TrebleMatch? match})> picks,
    DateTime now,
  ) {
    final newestFirst = picks.toList()
      ..sort((a, b) => b.pick.confirmedAt.compareTo(a.pick.confirmedAt));
    final held = <String>{};
    final states = <TrebleSlot, TrebleSlotState>{};
    for (final (:pick, :match) in newestFirst) {
      var state = match == null
          ? TrebleSlotState.pending
          : stateOf(pick, match, now);
      if (state != TrebleSlotState.reopened) {
        final Set<String> teams = heldTeams(pick, match);
        if (teams.any(held.contains)) {
          state = TrebleSlotState.reopened;
        } else {
          held.addAll(teams);
        }
      }
      states[pick.slot] = state;
    }
    return states;
  }

  /// The points of one player's week, from the state of each filled slot.
  static int pointsFor(Map<TrebleSlot, TrebleSlotState> states) =>
      TrebleSlot.values.every((slot) => states[slot] == TrebleSlotState.hit)
      ? points
      : 0;

  /// The teams [pick] keeps the other slots away from while it is locked; the
  /// three-goals slot holds both sides of its match.
  static Set<String> heldTeams(TreblePick pick, TrebleMatch? match) {
    final String? team = pick.teamKey;
    if (team != null) {
      return <String>{team};
    }
    return match == null
        ? const <String>{}
        : <String>{match.homeTeamKey, match.awayTeamKey};
  }

  static bool _holds(TreblePick pick, TrebleMatch match, int home, int away) {
    if (pick.slot == TrebleSlot.threeGoals) {
      return home + away >= goalsNeeded;
    }
    final bool isHome = pick.teamKey == match.homeTeamKey;
    if (!isHome && pick.teamKey != match.awayTeamKey) {
      return false;
    }
    final int scored = isHome ? home : away;
    final int conceded = isHome ? away : home;
    return pick.slot == TrebleSlot.winner ? scored > conceded : conceded == 0;
  }

  static DateTime _riyadhDay(DateTime instant) {
    final DateTime local = instant.toUtc().add(const Duration(hours: 3));
    return DateTime.utc(local.year, local.month, local.day);
  }
}
