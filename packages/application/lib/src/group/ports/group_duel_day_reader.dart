import 'package:application/src/group/ports/group_duel_store.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c3a
/// One duel of a day that was written, as it is read back.
final class GroupDuelDayPair {
  /// Creates a pair read from the store.
  const GroupDuelDayPair({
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

/// A day of a duels group as it was written: settled with its pairs, or
/// cancelled.
final class GroupDuelDayRead {
  /// Creates a day read from the store.
  const GroupDuelDayRead({
    required this.groupId,
    required this.cycleNo,
    required this.rosterSize,
    required this.day,
    required this.status,
    this.dayNo,
    this.resting,
    this.pairs = const <GroupDuelDayPair>[],
  });

  /// The group the day belongs to.
  final GroupId groupId;

  /// The 1-based number of the cycle the day belongs to.
  final int cycleNo;

  /// How many members the cycle's frozen roster has, which fixes how many
  /// days the cycle lasts (`GroupDuelPairingPolicy.daysPerCycle`).
  final int rosterSize;

  /// The Riyadh day, as a UTC midnight carrying that day.
  final DateTime day;

  /// Settled or cancelled.
  final GroupDuelDayStatus status;

  /// The 0-based number among the settled days of the cycle; null when the
  /// day is cancelled.
  final int? dayNo;

  /// The member with no opponent (an odd roster); null otherwise.
  final UserId? resting;

  /// The duels of the day; empty when the day is cancelled.
  final List<GroupDuelDayPair> pairs;
}

/// Read port: a day of a duels group as `GroupDuelStore` wrote it
/// (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// It serves `GetGroupDuelDay`. It only reads what was written when the day
/// was decided: the points of each pair are the stored ones, never worked out
/// again, so the day can never disagree with the store. The Postgres adapter
/// (tables `group.group_duel_days`, `group_duel_cycles`, `group_duel_members`
/// and `group_duel_pairs`, migration 0245) comes after the use-cases.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class GroupDuelDayReader {
  /// The day [day] (a UTC midnight carrying the Riyadh day) of [groupId], or
  /// `Ok(null)` when the group has no such day written: the day is not over
  /// yet, was never decided, or the group does not exist. A group that exists
  /// and a group that does not are told apart by the use-case, not here.
  Future<Result<GroupDuelDayRead?>> dayOf({
    required GroupId groupId,
    required DateTime day,
  });
}
