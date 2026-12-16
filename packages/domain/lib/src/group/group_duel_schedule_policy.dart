import 'package:domain/src/group/group_duel_outcome_policy.dart';
import 'package:domain/src/group/group_duel_pairing_policy.dart';
import 'package:domain/src/group/group_membership.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

// NKsqd08c1
/// What to do with a Riyadh day of a duels group once its matches are read.
enum GroupDuelDayReadiness {
  /// Not yet: the day has not been over long enough, or some of its matches
  /// are still unscored.
  wait,

  /// The day counts for nobody: no match of it was settled.
  cancel,

  /// The day is decided from the points its matches gave.
  play,
}

/// When the days of a `duels` group are decided, who takes part in a cycle and
/// when a cycle is over (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// A day is a Riyadh calendar day, carried as a UTC midnight that holds that
/// day's year, month and day (the shape `riyadhDayOf` returns in the
/// application). The rules here are the ones the database cannot hold:
///
/// * A day is read [grace] after it ended, so a late kickoff correction made
///   just after midnight is not frozen out.
/// * A day is decided once every match that kicked off in it is settled. A
///   match that stays unsettled holds the day back for [patience] at most,
///   after which the day is decided with the matches that were settled: days
///   are written in order, so one stuck match must not stop the days after it.
/// * A day with no settled match is cancelled (owner's decision of
///   2026-12-15).
/// * The members of a cycle are the members of the group who joined before its
///   first day began. A group starts on the first day after its sixth member
///   joined, and a new cycle on the day after the last day written (or on that
///   first day, when it is later).
abstract final class GroupDuelSchedulePolicy {
  /// Riyadh is UTC+3 all year round (no daylight saving).
  static const Duration riyadhOffset = Duration(hours: 3);

  /// How long a day must have been over before it is read.
  static const Duration grace = Duration(hours: 3);

  /// How long, after a day ended, it waits for matches that are not settled.
  static const Duration patience = Duration(hours: 48);

  /// The Riyadh day that [instant] falls in.
  static DateTime dayOf(DateTime instant) {
    final local = instant.toUtc().add(riyadhOffset);
    return DateTime.utc(local.year, local.month, local.day);
  }

  /// The day after [day].
  static DateTime nextDay(DateTime day) {
    final utc = day.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day + 1);
  }

  /// The instant (UTC) the Riyadh day [day] begins.
  static DateTime startOf(DateTime day) {
    final utc = day.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day).subtract(riyadhOffset);
  }

  /// The instant (UTC) the Riyadh day [day] ends: where the next day begins.
  static DateTime endOf(DateTime day) => startOf(nextDay(day));

  /// Whether [day] has been over for [grace] at [now], so it can be read.
  static bool isDue({required DateTime day, required DateTime now}) =>
      !now.toUtc().isBefore(endOf(day).add(grace));

  /// The first day a cycle can begin, or null while the group has fewer than
  /// the six members a duels group needs.
  ///
  /// It is the first day that begins at or after the moment the sixth member
  /// joined, and not before the day after [lastDay] (the newest day already
  /// written for the group, if any). A group moved to duels at [since] also
  /// starts no earlier than the day after that one.
  static DateTime? firstDay({
    required List<GroupMembership> members,
    DateTime? lastDay,
    DateTime? since,
  }) {
    if (members.length < GroupDuelPairingPolicy.minMembers) {
      return null;
    }
    final joined = <DateTime>[
      for (final member in members) member.joinedAt.toUtc(),
    ]..sort();
    final sixth = joined[GroupDuelPairingPolicy.minMembers - 1];
    var day = dayOf(sixth);
    if (startOf(day).isBefore(sixth)) {
      day = nextDay(day);
    }
    if (since != null) {
      final converted = nextDay(dayOf(since));
      if (converted.isAfter(day)) {
        day = converted;
      }
    }
    if (lastDay != null) {
      final after = nextDay(lastDay);
      if (after.isAfter(day)) {
        day = after;
      }
    }
    return day;
  }

  /// The members of a cycle whose first day is [day]: those who joined before
  /// that day began (at its first instant, or earlier).
  static List<UserId> rosterOf({
    required List<GroupMembership> members,
    required DateTime day,
  }) {
    final start = startOf(day);
    return List<UserId>.unmodifiable(<UserId>[
      for (final member in members)
        if (!member.joinedAt.toUtc().isAfter(start)) member.userId,
    ]);
  }

  /// Whether a cycle of [memberCount] members with [settledDays] settled days
  /// is over: everyone has met everyone.
  static bool cycleComplete({
    required int memberCount,
    required int settledDays,
  }) => settledDays >= GroupDuelPairingPolicy.daysPerCycle(memberCount);

  /// What to do with [day] at [now], given how many matches kicked off in it
  /// ([fixtures]) and how many of them are settled ([settledFixtures]).
  static Result<GroupDuelDayReadiness> readiness({
    required DateTime day,
    required DateTime now,
    required int fixtures,
    required int settledFixtures,
  }) {
    if (fixtures < 0 || settledFixtures < 0 || settledFixtures > fixtures) {
      return const Result.err(
        AppError.invariant(
          'group_duel.invalid_counts',
          'The settled matches of a day cannot exceed its matches.',
        ),
      );
    }
    if (!isDue(day: day, now: now)) {
      return const Result.ok(GroupDuelDayReadiness.wait);
    }
    if (fixtures == 0) {
      return const Result.ok(GroupDuelDayReadiness.cancel);
    }
    final everySettled = settledFixtures == fixtures;
    final waitedLongEnough = !now.toUtc().isBefore(endOf(day).add(patience));
    if (everySettled || waitedLongEnough) {
      return Result.ok(
        GroupDuelOutcomePolicy.dayCounts(settledFixtures)
            ? GroupDuelDayReadiness.play
            : GroupDuelDayReadiness.cancel,
      );
    }
    return const Result.ok(GroupDuelDayReadiness.wait);
  }
}
