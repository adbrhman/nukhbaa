// NKsqd10m3
import 'package:application/src/admin/ports/owner_switches.dart';
import 'package:application/src/group/ports/fixture_settlement_reader.dart';
import 'package:application/src/group/ports/group_duel_day_reader.dart';
import 'package:application/src/group/ports/group_duel_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/group/ports/group_roster_store.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/leaderboard/ports/week_readers.dart'; // NKsqd10m4
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c3c
/// One duel of a day, with the names of its two members.
final class GroupDuelDayDuelView {
  /// Creates the view of one duel.
  const GroupDuelDayDuelView({
    required this.first,
    required this.second,
    required this.firstPoints,
    required this.secondPoints,
    required this.result,
    this.firstName,
    this.secondName,
  });

  /// The member listed first.
  final UserId first;

  /// The member listed second.
  final UserId second;

  /// The first member's display name; null when the member has none or has
  /// left the group.
  final String? firstName;

  /// The second member's display name; null when the member has none or has
  /// left the group.
  final String? secondName;

  /// The first member's points that day, as stored.
  final int firstPoints;

  /// The second member's points that day, as stored.
  final int secondPoints;

  /// How the duel ended, as stored.
  final GroupDuelResult result;
}

/// A day of a duels group as a member sees it.
final class GroupDuelDayView {
  /// Creates the view of a day.
  const GroupDuelDayView({
    required this.groupId,
    required this.cycleNo,
    required this.rosterSize,
    required this.day,
    required this.status,
    this.dayNo,
    this.resting,
    this.restingName,
    this.duels = const <GroupDuelDayDuelView>[],
  });

  /// The group the day belongs to.
  final GroupId groupId;

  /// The 1-based number of the cycle the day belongs to.
  final int cycleNo;

  /// How many members the cycle's frozen roster has.
  final int rosterSize;

  /// The Riyadh day, as a UTC midnight carrying that day.
  final DateTime day;

  /// Settled or cancelled; null for today's duels before they are decided
  /// (NKsqd10m5).
  final GroupDuelDayStatus? status;

  /// The 0-based number among the settled days of the cycle; null when the
  /// day is cancelled.
  final int? dayNo;

  /// The member with no opponent that day (an odd roster); null otherwise.
  final UserId? resting;

  /// The resting member's display name; null when none is known.
  final String? restingName;

  /// The duels of the day; empty when the day is cancelled.
  final List<GroupDuelDayDuelView> duels;
}

/// Query use-case: the duels of one day of a `duels` group -- who met whom,
/// the points each scored that day and how each duel ended
/// (docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// It only reads what `GroupDuelStore` wrote when the day was decided. The
/// points and the results are the stored ones and are never worked out
/// again, so this can never disagree with the day that was settled. A day
/// that was cancelled (no match of it was settled) comes back with no duels.
/// A day not written yet, or a group that does not play duels, comes back as
/// `Ok(null)`.
///
/// Only a member of the group sees it, refused otherwise as
/// [ErrorKind.authorization] `group.not_a_member`, the same answer whether or
/// not the group exists. [day] is a Riyadh day written `YYYY-MM-DD`; anything
/// else is refused as [ErrorKind.validation] `group_duel.day_malformed`.
///
/// Names come from the group's roster (by user id, like the roster screen),
/// and are decoration: when that read fails, or a member has none, the day is
/// returned without the name rather than not at all. A member who left the
/// group after the cycle began keeps their duel but has no name.
///
/// Never throws; returns a typed [Result].
final class GetGroupDuelDay {
  /// Creates the use-case over its collaborators.
  const GetGroupDuelDay({
    required GroupRepository groups,
    required GroupDuelDayReader days,
    GroupRosterStore? roster,
    GroupDuelStore? store, // NKsqd10m6
    WeekFixtureReader? fixtureReader,
    OwnerSwitches? switches,
    FixtureSettlementReader? settlementReader, // NKsqd10q1
    WeekTotalsReader? totalsReader,
    DateTime Function()? now,
  }) : _groups = groups,
       _days = days,
       _roster = roster,
       _store = store,
       _fixtures = fixtureReader,
       _switches = switches,
       _settlement = settlementReader,
       _totals = totalsReader,
       _now = now;

  final GroupRepository _groups;
  final GroupDuelDayReader _days;
  final GroupRosterStore? _roster;
  final GroupDuelStore? _store; // NKsqd10m7
  final WeekFixtureReader? _fixtures;
  final OwnerSwitches? _switches;
  final FixtureSettlementReader? _settlement; // NKsqd10q2
  final WeekTotalsReader? _totals;
  final DateTime Function()? _now;

  /// The day [day] (`YYYY-MM-DD`) of [groupId] as [principal] may see it.
  Future<Result<GroupDuelDayView?>> call({
    required AuthenticatedUser principal,
    required String groupId,
    required String day,
    bool upcoming = false, // NKsqd10m8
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

    final DateTime? riyadhDay = _parseDay(day);
    if (riyadhDay == null) {
      return const Result.err(
        AppError.validation(
          'group_duel.day_malformed',
          'The day must be a real date written YYYY-MM-DD',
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

    final read = await _days.dayOf(groupId: group, day: riyadhDay);
    if (read is Err<GroupDuelDayRead?>) {
      return Result.err(read.error);
    }
    final GroupDuelDayRead? stored = (read as Ok<GroupDuelDayRead?>).value;
    if (stored == null) {
      // NKsqd10m9
      if (!upcoming) {
        return const Result.ok(null);
      }
      return _upcoming(group, riyadhDay, members.value);
    }

    final Map<String, String> names = await _names(group);
    return Result.ok(
      GroupDuelDayView(
        groupId: stored.groupId,
        cycleNo: stored.cycleNo,
        rosterSize: stored.rosterSize,
        day: stored.day,
        status: stored.status,
        dayNo: stored.dayNo,
        resting: stored.resting,
        restingName: stored.resting == null
            ? null
            : names[stored.resting!.value],
        duels: <GroupDuelDayDuelView>[
          for (final GroupDuelDayPair pair in stored.pairs)
            GroupDuelDayDuelView(
              first: pair.first,
              second: pair.second,
              firstName: names[pair.first.value],
              secondName: names[pair.second.value],
              firstPoints: pair.firstPoints,
              secondPoints: pair.secondPoints,
              result: pair.result,
            ),
        ],
      ),
    );
  }

  // NKsqd10n1
  /// Who meets whom today, worked out the way the settlement will work it out
  /// and never written. Days before today that still wait to be decided are
  /// counted as played when they have matches, so the answer can differ only
  /// if such a day ends up cancelled.
  Future<Result<GroupDuelDayView?>> _upcoming(
    GroupId group,
    DateTime day,
    List<GroupMembership> members,
  ) async {
    const Result<GroupDuelDayView?> none = Result.ok(null);
    final GroupDuelStore? store = _store;
    final WeekFixtureReader? fixtures = _fixtures;
    final OwnerSwitches? switches = _switches;
    if (store == null || fixtures == null || switches == null) {
      return none;
    }
    final DateTime today = GroupDuelSchedulePolicy.dayOf(
      _now?.call() ?? DateTime.now(),
    );
    if (day != today) {
      return none;
    }
    final on = await switches.isOn(OwnerSwitch.groupDuels);
    if (on is Err<bool>) {
      return Result.err(on.error);
    }
    if (!(on as Ok<bool>).value) {
      return none;
    }
    final found = await _groups.findGroup(group);
    if (found is Err<Group?>) {
      return Result.err(found.error);
    }
    final Group? circle = (found as Ok<Group?>).value;
    if (circle == null || circle.system != GroupSystem.duels) {
      return none;
    }
    final read = await store.stateOf(group);
    if (read is Err<GroupDuelState>) {
      return Result.err(read.error);
    }
    final GroupDuelState state = (read as Ok<GroupDuelState>).value;

    final GroupDuelCycleState? cycle = state.cycle;
    DateTime? lastDay = state.lastDay;
    DateTime? startsOn = cycle?.startsOn;
    List<UserId> roster = cycle?.roster ?? const <UserId>[];
    var cycleNo = cycle?.cycleNo ?? 0;
    var played = cycle?.settledDays ?? 0;

    // The bound keeps a long unsettled backlog from being walked on a read.
    for (var step = 0; step < 62; step++) {
      if (startsOn == null ||
          GroupDuelSchedulePolicy.cycleComplete(
            memberCount: roster.length,
            settledDays: played,
          )) {
        final DateTime? first = GroupDuelSchedulePolicy.firstDay(
          members: members,
          lastDay: lastDay,
          since: circle.duelsSince,
        );
        if (first == null || first.isAfter(today)) {
          return none;
        }
        startsOn = first;
        roster = GroupDuelSchedulePolicy.rosterOf(members: members, day: first);
        cycleNo++;
        played = 0;
      }
      final DateTime next = lastDay == null || lastDay.isBefore(startsOn)
          ? startsOn
          : GroupDuelSchedulePolicy.nextDay(lastDay);
      if (next.isAfter(today)) {
        return none;
      }
      final span = await fixtures.fixturesBetween(
        fromAt: GroupDuelSchedulePolicy.startOf(next),
        toAt: GroupDuelSchedulePolicy.endOf(next),
      );
      if (span is Err<List<FixtureRef>>) {
        return Result.err(span.error);
      }
      final List<FixtureRef> dayFixtures = (span as Ok<List<FixtureRef>>).value;
      final bool hasMatches = dayFixtures.isNotEmpty;
      if (next != today) {
        if (hasMatches) {
          played++;
        }
        lastDay = next;
        continue;
      }
      if (!hasMatches) {
        return none;
      }
      final plan = GroupDuelPairingPolicy.dayOf(
        members: roster,
        dayIndex: played,
      );
      if (plan is Err<GroupDuelDay>) {
        return Result.err(plan.error);
      }
      final GroupDuelDay pairing = (plan as Ok<GroupDuelDay>).value;
      final Map<String, int> live = await _livePoints(roster, dayFixtures);
      final Map<String, String> names = await _names(group);
      return Result.ok(
        GroupDuelDayView(
          groupId: group,
          cycleNo: cycleNo,
          rosterSize: roster.length,
          day: today,
          status: null,
          dayNo: played,
          resting: pairing.resting,
          restingName: pairing.resting == null
              ? null
              : names[pairing.resting!.value],
          duels: <GroupDuelDayDuelView>[
            for (final GroupDuelPair pair in pairing.pairs)
              GroupDuelDayDuelView(
                first: pair.first,
                second: pair.second,
                firstName: names[pair.first.value],
                secondName: names[pair.second.value],
                firstPoints: live[pair.first.value] ?? 0,
                secondPoints: live[pair.second.value] ?? 0,
                result: _resultOf(
                  live[pair.first.value] ?? 0,
                  live[pair.second.value] ?? 0,
                ),
              ),
          ],
        ),
      );
    }
    return none;
  }

  // NKsqd10q3
  /// Points each member of [roster] has scored so far today, from the
  /// fixtures already settled for the roster (the definition the settlement
  /// uses). Decoration: any failure reads as no points yet.
  Future<Map<String, int>> _livePoints(
    List<UserId> roster,
    List<FixtureRef> fixtures,
  ) async {
    final FixtureSettlementReader? settlement = _settlement;
    final WeekTotalsReader? totals = _totals;
    if (settlement == null || totals == null || fixtures.isEmpty) {
      return const <String, int>{};
    }
    final read = await settlement.settledAmong(
      fixtures: fixtures,
      players: roster,
    );
    if (read is Err<Set<FixtureRef>>) {
      return const <String, int>{};
    }
    final Set<FixtureRef> done = (read as Ok<Set<FixtureRef>>).value;
    final List<FixtureRef> settled = <FixtureRef>[
      for (final FixtureRef fixture in fixtures)
        if (done.contains(fixture)) fixture,
    ];
    if (settled.isEmpty) {
      return const <String, int>{};
    }
    final sums = await totals.totalsByUser(settled);
    if (sums is Err<List<WeekPlayerTotals>>) {
      return const <String, int>{};
    }
    return <String, int>{
      for (final WeekPlayerTotals line
          in (sums as Ok<List<WeekPlayerTotals>>).value)
        line.userId.value: line.totalPoints,
    };
  }

  static GroupDuelResult _resultOf(int first, int second) => first == second
      ? GroupDuelResult.draw
      : first > second
      ? GroupDuelResult.firstWins
      : GroupDuelResult.secondWins;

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

  /// [raw] as a UTC midnight carrying that Riyadh day, or null when it is not
  /// `YYYY-MM-DD` or not a real day (2026-02-30 is not one).
  static DateTime? _parseDay(String raw) {
    final RegExpMatch? match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})$',
    ).firstMatch(raw);
    if (match == null) {
      return null;
    }
    final int year = int.parse(match.group(1)!);
    final int month = int.parse(match.group(2)!);
    final int dayOfMonth = int.parse(match.group(3)!);
    final DateTime parsed = DateTime.utc(year, month, dayOfMonth);
    if (parsed.year != year ||
        parsed.month != month ||
        parsed.day != dayOfMonth) {
      return null;
    }
    return parsed;
  }
}
