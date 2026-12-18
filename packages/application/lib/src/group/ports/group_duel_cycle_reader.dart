import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c4b
/// A cycle of a duels group as it was written: its frozen roster and every
/// duel played in it so far.
final class GroupDuelCycleRead {
  /// Creates a cycle read from the store.
  const GroupDuelCycleRead({
    required this.groupId,
    required this.cycleNo,
    required this.startsOn,
    required this.roster,
    required this.settledDays,
    required this.meetings,
  });

  /// The group the cycle belongs to.
  final GroupId groupId;

  /// The 1-based number of the cycle.
  final int cycleNo;

  /// The first Riyadh day of the cycle, as a UTC midnight carrying that day.
  final DateTime startsOn;

  /// The members who take part, frozen when the first day of the cycle was
  /// written. A member who left the group later is still listed.
  final List<UserId> roster;

  /// How many days of the cycle are settled (cancelled days take no number).
  final int settledDays;

  /// Every duel played in the settled days of the cycle, oldest day first,
  /// with the points and the result as stored.
  final List<GroupDuelMeeting> meetings;
}

/// Read port: a cycle of a duels group with all its duels, as
/// `GroupDuelStore` wrote them (docs/handoff/two-leg-duels-plan.md, section
/// 6b).
///
/// It serves `GetGroupDuelStandings`. It only reads what was written when the
/// days were decided; nothing is worked out again, so the standings built from
/// it can never disagree with the days. It is a port of its own beside
/// `GroupDuelDayReader`: a day and a whole cycle are read by different
/// queries and change for different reasons. The Postgres adapter (tables
/// `group.group_duel_cycles`, `group_duel_members`, `group_duel_days` and
/// `group_duel_pairs`, migration 0245) comes after the use-cases.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class GroupDuelCycleReader {
  /// The cycle [cycleNo] of [groupId], or the newest cycle when [cycleNo] is
  /// null. `Ok(null)` when the group has no such cycle: it has played none,
  /// the number is beyond the newest, it does not play duels, or it does not
  /// exist. A group that exists and a group that does not are told apart by
  /// the use-case, not here.
  Future<Result<GroupDuelCycleRead?>> cycleOf({
    required GroupId groupId,
    int? cycleNo,
  });
}
