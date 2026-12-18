import 'package:application/src/group/ports/group_duel_cycle_reader.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/group/ports/group_roster_store.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c4b
/// One member's line in the standings of a cycle, with the member's name.
final class GroupDuelStandingRowView {
  /// Creates the view of one line.
  const GroupDuelStandingRowView({
    required this.userId,
    required this.rank,
    required this.played,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.pointsFor,
    required this.leaguePoints,
    this.name,
    this.lastDuel,
  });

  /// The member.
  final UserId userId;

  /// The member's display name; null when the member has none or has left
  /// the group.
  final String? name;

  /// The 1-based place; members level on every ordering key share a place and
  /// the next place after them is skipped (1, 1, 3).
  final int rank;

  /// How many duels the member played in the cycle.
  final int played;

  /// How many of them the member won.
  final int wins;

  /// How many of them were level.
  final int draws;

  /// How many of them the member lost.
  final int losses;

  /// The member's daily points added up over the cycle's duels.
  final int pointsFor;

  /// The league points: 3 for a win, 1 for a draw, 0 for a loss.
  final int leaguePoints;

  /// The member's latest settled duel of the cycle; null while the member
  /// has played none.
  final GroupDuelLastDuelView? lastDuel;
}

/// How a member's latest duel ended, from that member's own side.
enum GroupDuelLastOutcome {
  /// The member scored more.
  win,

  /// Both scored the same.
  draw,

  /// The member scored less.
  loss,
}

/// A member's latest settled duel of the cycle, from that member's side.
///
/// It is read from the same stored duels the standings are counted from, so
/// it can never disagree with them.
final class GroupDuelLastDuelView {
  /// Creates the view of one duel.
  const GroupDuelLastDuelView({
    required this.opponentId,
    required this.outcome,
    required this.ownPoints,
    required this.opponentPoints,
    this.opponentName,
  });

  /// The member who was faced.
  final UserId opponentId;

  /// The opponent's display name; null when the opponent has none or has
  /// left the group.
  final String? opponentName;

  /// How the duel ended for the member.
  final GroupDuelLastOutcome outcome;

  /// The member's points that day.
  final int ownPoints;

  /// The opponent's points that day.
  final int opponentPoints;
}

/// The standings of one cycle of a duels group as a member sees them.
final class GroupDuelStandingsView {
  /// Creates the view of the standings.
  const GroupDuelStandingsView({
    required this.groupId,
    required this.cycleNo,
    required this.startsOn,
    required this.daysInCycle,
    required this.settledDays,
    required this.rows,
  });

  /// The group the cycle belongs to.
  final GroupId groupId;

  /// The 1-based number of the cycle.
  final int cycleNo;

  /// The first Riyadh day of the cycle, as a UTC midnight carrying that day.
  final DateTime startsOn;

  /// How many settled days the cycle lasts: everyone meets everyone once
  /// (`GroupDuelPairingPolicy.daysPerCycle` of the frozen roster).
  final int daysInCycle;

  /// How many days of the cycle are settled so far.
  final int settledDays;

  /// One line per member of the cycle's roster, best first.
  final List<GroupDuelStandingRowView> rows;

  /// Whether every day of the cycle is settled, so the standings are final.
  bool get isComplete => settledDays >= daysInCycle;
}

/// Query use-case: the standings of one cycle of a `duels` group -- league
/// points (3 for a win, 1 for a draw), then wins, then daily points
/// (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// It counts the duels `GroupDuelStore` wrote with `GroupDuelStandings`, so
/// the standings can never disagree with the days they come from. [cycleNo]
/// null means the newest cycle. A cycle that does not exist (the group has
/// played none, the number is beyond the newest, or the group does not play
/// duels) comes back as `Ok(null)`. Stored duels that do not add up (a
/// duel naming someone outside the cycle's roster, a result that disagrees
/// with its points) come back as the invariant error of
/// `GroupDuelStandings`, because they mean the store is not what the cycle
/// wrote.
///
/// Only a member of the group sees it, refused otherwise as
/// [ErrorKind.authorization] `group.not_a_member`, the same answer whether or
/// not the group exists. A [cycleNo] below 1 is refused as
/// [ErrorKind.validation] `group_duel.cycle_malformed`.
///
/// Names come from the group's roster (by user id, like the roster screen),
/// and are decoration: when that read fails, or a member has none, the line is
/// returned without the name rather than not at all. A member who left the
/// group after the cycle began keeps their line but has no name.
///
/// Never throws; returns a typed [Result].
final class GetGroupDuelStandings {
  /// Creates the use-case over its collaborators.
  const GetGroupDuelStandings({
    required GroupRepository groups,
    required GroupDuelCycleReader cycles,
    GroupRosterStore? roster,
  }) : _groups = groups,
       _cycles = cycles,
       _roster = roster;

  final GroupRepository _groups;
  final GroupDuelCycleReader _cycles;
  final GroupRosterStore? _roster;

  /// The standings of cycle [cycleNo] (the newest when null) of [groupId] as
  /// [principal] may see them.
  Future<Result<GroupDuelStandingsView?>> call({
    required AuthenticatedUser principal,
    required String groupId,
    int? cycleNo,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final groupResult = GroupId.tryParse(groupId);
    if (groupResult is Err<GroupId>) {
      return Result.err(groupResult.error);
    }
    final GroupId group = (groupResult as Ok<GroupId>).value;

    if (cycleNo != null && cycleNo < 1) {
      return const Result.err(
        AppError.validation(
          'group_duel.cycle_malformed',
          'The cycle number must be 1 or more',
        ),
      );
    }

    final members = await _groups.listMemberships(group);
    if (members is Err<List<GroupMembership>>) {
      return Result.err(members.error);
    }
    final bool isMember = (members as Ok<List<GroupMembership>>).value.any(
      (GroupMembership m) => m.userId.value == principal.userId.value,
    );
    if (!isMember) {
      return const Result.err(
        AppError.authorization(
          'group.not_a_member',
          'Only a member of the group may view its duels',
        ),
      );
    }

    final read = await _cycles.cycleOf(groupId: group, cycleNo: cycleNo);
    if (read is Err<GroupDuelCycleRead?>) {
      return Result.err(read.error);
    }
    final GroupDuelCycleRead? cycle = (read as Ok<GroupDuelCycleRead?>).value;
    if (cycle == null) {
      return const Result.ok(null);
    }

    final standings = GroupDuelStandings.of(
      roster: cycle.roster,
      meetings: cycle.meetings,
    );
    if (standings is Err<List<GroupDuelStandingRow>>) {
      return Result.err(standings.error);
    }
    final List<GroupDuelStandingRow> rows =
        (standings as Ok<List<GroupDuelStandingRow>>).value;

    final Map<String, String> names = await _names(group);
    final Map<String, GroupDuelLastDuelView> lastDuels = _lastDuels(
      cycle.meetings,
      names,
    );
    return Result.ok(
      GroupDuelStandingsView(
        groupId: cycle.groupId,
        cycleNo: cycle.cycleNo,
        startsOn: cycle.startsOn,
        daysInCycle: GroupDuelPairingPolicy.daysPerCycle(cycle.roster.length),
        settledDays: cycle.settledDays,
        rows: <GroupDuelStandingRowView>[
          for (final GroupDuelStandingRow row in rows)
            GroupDuelStandingRowView(
              userId: row.userId,
              name: names[row.userId.value],
              rank: row.rank,
              played: row.played,
              wins: row.wins,
              draws: row.draws,
              losses: row.losses,
              pointsFor: row.pointsFor,
              leaguePoints: row.leaguePoints,
              lastDuel: lastDuels[row.userId.value],
            ),
        ],
      ),
    );
  }

  /// The latest duel of every member who played, from that member's side.
  ///
  /// The port lists the duels oldest first, so the last one met for a member
  /// is the latest.
  static Map<String, GroupDuelLastDuelView> _lastDuels(
    List<GroupDuelMeeting> meetings,
    Map<String, String> names,
  ) {
    final Map<String, GroupDuelLastDuelView> latest =
        <String, GroupDuelLastDuelView>{};
    for (final GroupDuelMeeting meeting in meetings) {
      latest[meeting.first.value] = GroupDuelLastDuelView(
        opponentId: meeting.second,
        opponentName: names[meeting.second.value],
        outcome: switch (meeting.result) {
          GroupDuelResult.firstWins => GroupDuelLastOutcome.win,
          GroupDuelResult.secondWins => GroupDuelLastOutcome.loss,
          GroupDuelResult.draw => GroupDuelLastOutcome.draw,
        },
        ownPoints: meeting.firstPoints,
        opponentPoints: meeting.secondPoints,
      );
      latest[meeting.second.value] = GroupDuelLastDuelView(
        opponentId: meeting.first,
        opponentName: names[meeting.first.value],
        outcome: switch (meeting.result) {
          GroupDuelResult.firstWins => GroupDuelLastOutcome.loss,
          GroupDuelResult.secondWins => GroupDuelLastOutcome.win,
          GroupDuelResult.draw => GroupDuelLastOutcome.draw,
        },
        ownPoints: meeting.secondPoints,
        opponentPoints: meeting.firstPoints,
      );
    }
    return latest;
  }

  Future<Map<String, String>> _names(GroupId group) async {
    final roster = _roster;
    if (roster == null) {
      return const <String, String>{};
    }
    return switch (await roster.memberDisplayNames(group)) {
      Ok<Map<String, String>>(:final value) => value,
      Err<Map<String, String>>() => const <String, String>{},
    };
  }
}
