import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c2
/// How a day of a duels group was decided: the `status` of a row of
/// `group.group_duel_days` (migration 0245).
enum GroupDuelDayStatus {
  /// The day was played: it has a number in its cycle and its pairs.
  settled,

  /// No match of the day was settled: it counts for nobody and has no number.
  cancelled;

  /// The token the database stores.
  String get wireValue => switch (this) {
    GroupDuelDayStatus.settled => 'settled',
    GroupDuelDayStatus.cancelled => 'cancelled',
  };
}

/// The newest cycle of a duels group, with its frozen roster.
final class GroupDuelCycleState {
  /// Creates the state of a cycle.
  const GroupDuelCycleState({
    required this.id,
    required this.cycleNo,
    required this.startsOn,
    required this.roster,
    required this.settledDays,
  });

  /// The cycle's identity.
  final GroupDuelCycleId id;

  /// 1-based, in the order the cycles were made.
  final int cycleNo;

  /// The first Riyadh day of the cycle, as a UTC midnight carrying that day.
  final DateTime startsOn;

  /// The members who take part, frozen when the first day of the cycle was
  /// written.
  final List<UserId> roster;

  /// How many days of the cycle are settled: the number the next settled day
  /// takes (cancelled days take none).
  final int settledDays;
}

/// Where a duels group stands: its newest cycle and the newest day written.
final class GroupDuelState {
  /// Creates the state of a group.
  const GroupDuelState({this.cycle, this.lastDay});

  /// The newest cycle, or null while the group has played none.
  final GroupDuelCycleState? cycle;

  /// The newest Riyadh day written for the group (settled or cancelled), as a
  /// UTC midnight carrying that day, or null while none is.
  final DateTime? lastDay;
}

/// A cycle written together with its first day.
final class GroupDuelNewCycle {
  /// Creates a new cycle.
  const GroupDuelNewCycle({
    required this.id,
    required this.cycleNo,
    required this.startsOn,
    required this.roster,
  });

  /// The cycle's identity.
  final GroupDuelCycleId id;

  /// 1-based: one more than the newest cycle's.
  final int cycleNo;

  /// The first Riyadh day of the cycle.
  final DateTime startsOn;

  /// The members who take part.
  final List<UserId> roster;
}

/// One duel of a settled day, with the result already decided.
final class GroupDuelPairWrite {
  /// Creates a pair to write.
  const GroupDuelPairWrite({
    required this.first,
    required this.second,
    required this.firstPoints,
    required this.secondPoints,
    required this.result,
  });

  /// The member listed first.
  final UserId first;

  /// The member listed second.
  final UserId second;

  /// The first member's points that day.
  final int firstPoints;

  /// The second member's points that day.
  final int secondPoints;

  /// How the duel ended; agrees with the points.
  final GroupDuelResult result;
}

/// One decided day to write, with its pairs, and the cycle it opens when it is
/// the first day of a new cycle.
final class GroupDuelDayWrite {
  /// Creates a day to write.
  const GroupDuelDayWrite({
    required this.groupId,
    required this.cycleId,
    required this.dayId,
    required this.day,
    required this.status,
    this.newCycle,
    this.dayNo,
    this.resting,
    this.pairs = const <GroupDuelPairWrite>[],
  });

  /// The group the day belongs to.
  final GroupId groupId;

  /// The cycle the day belongs to: the current one, or [newCycle]'s.
  final GroupDuelCycleId cycleId;

  /// The day's identity.
  final GroupDuelDayId dayId;

  /// The Riyadh day, as a UTC midnight carrying that day.
  final DateTime day;

  /// Settled or cancelled.
  final GroupDuelDayStatus status;

  /// Set when this is the first day of a cycle that does not exist yet: the
  /// cycle and its roster are written first, in the same transaction.
  final GroupDuelNewCycle? newCycle;

  /// The 0-based number among the settled days of the cycle; null when the
  /// day is cancelled.
  final int? dayNo;

  /// The member with no opponent (an odd roster); null otherwise.
  final UserId? resting;

  /// The duels of the day; empty when the day is cancelled.
  final List<GroupDuelPairWrite> pairs;
}

/// Port for the daily duels of a duels group (tables `group.group_duel_cycles`,
/// `group_duel_members`, `group_duel_days` and `group_duel_pairs`, migration
/// 0245; docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// The Postgres adapter comes after the use-cases. The tables are written once
/// and never changed, and a day is written when it is decided, so the store
/// has one write: a day, with its pairs and, for the first day of a cycle, the
/// cycle and its roster.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class GroupDuelStore {
  /// The newest cycle of [groupId] with its roster, and the newest day written
  /// for it. A group that has played nothing has neither.
  Future<Result<GroupDuelState>> stateOf(GroupId groupId);

  /// Writes [write] in one transaction: the new cycle and its roster (when
  /// [GroupDuelDayWrite.newCycle] is set), then the day, then its pairs. The
  /// group's row is locked first, so two runs cannot write the same day.
  ///
  /// A day that is already written, or is not the next one of the group (the
  /// database's guards of 0245) -> [ErrorKind.invariant] with the code
  /// `group_duel.day_exists`; the use-case takes it as "another run was
  /// first". Any other guard the database raises is [ErrorKind.invariant]
  /// with the code `group_duel.write_refused`.
  Future<Result<void>> writeDay(GroupDuelDayWrite write);
}
