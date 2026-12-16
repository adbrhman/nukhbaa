import 'package:application/src/common/id_generator.dart';
import 'package:application/src/group/ports/fixture_settlement_reader.dart';
import 'package:application/src/group/ports/group_duel_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/leaderboard/ports/week_readers.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd08c2
/// Use-case: settles the days of one duels group that are ready to be decided
/// (sqd08, docs/handoff/two-leg-duels-plan.md, section 6b).
///
/// **Which days.** The group's days are written in order, one at a time, from
/// the first day of its newest cycle (or of a new cycle, once the newest one is
/// complete) up to the first day that is not ready. A day is ready when
/// `GroupDuelSchedulePolicy.readiness` says so: it has been over for a few
/// hours and every match that kicked off in it is settled, or it has waited
/// 48 hours for a match that is not. A day with no settled match is written as
/// cancelled and counts for nobody.
///
/// A group moved to duels (`duelsSince`) starts no earlier than the day after
/// the move, so the days before it are never settled (sqd10c).
///
/// **Who plays.** The roster of a cycle is the group's members who joined
/// before its first day began, frozen when that day is written. A group with
/// fewer than six members starts no cycle.
///
/// **The points.** A member's points on a day are the stored fixture scores of
/// the settled matches that kicked off in it (`WeekTotalsReader`, the reader
/// the week board uses), so a day of the group can never disagree with the
/// week board. A member who scored nothing has 0, and two members level on
/// points draw. The matches are paired by `GroupDuelPairingPolicy` and each
/// duel is decided by `GroupDuelOutcomePolicy`.
///
/// **Idempotent.** A day is written once, with its pairs, in one transaction.
/// A run that finds nothing ready writes nothing, and a run that meets a day
/// another run wrote first stops without error, so the job is safe to run as
/// often as the scheduler likes.
///
/// **Catch-up.** A missed run is made good by the next one, [maxDaysPerRun]
/// days at a time.
///
/// Never throws; returns a typed [Result] with the number of days written.
final class SettleGroupDuel {
  /// Creates the use-case over its collaborators.
  const SettleGroupDuel({
    required GroupRepository groups,
    required GroupDuelStore store,
    required WeekFixtureReader fixtureReader,
    required FixtureSettlementReader settlementReader,
    required WeekTotalsReader totalsReader,
    required IdGenerator idGenerator,
    this.maxDaysPerRun = 60,
  }) : _groups = groups,
       _store = store,
       _fixtures = fixtureReader,
       _settlement = settlementReader,
       _totals = totalsReader,
       _ids = idGenerator;

  final GroupRepository _groups;
  final GroupDuelStore _store;
  final WeekFixtureReader _fixtures;
  final FixtureSettlementReader _settlement;
  final WeekTotalsReader _totals;
  final IdGenerator _ids;

  /// The most days a single run writes for the group.
  final int maxDaysPerRun;

  /// Settles what is ready for [group] as of [now].
  Future<Result<int>> call({
    required GroupId group,
    required DateTime now,
  }) async {
    final found = await _groups.findGroup(group);
    if (found is Err<Group?>) {
      return Result.err(found.error);
    }
    final Group? stored = (found as Ok<Group?>).value;
    if (stored == null) {
      return const Result.err(
        AppError.invariant(
          'group_duel.group_not_found',
          'The group does not exist.',
        ),
      );
    }
    if (stored.system != GroupSystem.duels) {
      return const Result.err(
        AppError.invariant(
          'group_duel.not_a_duels_group',
          'The group does not play duels.',
        ),
      );
    }

    final listed = await _groups.listMemberships(group);
    if (listed is Err<List<GroupMembership>>) {
      return Result.err(listed.error);
    }
    final List<GroupMembership> members =
        (listed as Ok<List<GroupMembership>>).value;

    var written = 0;
    while (written < maxDaysPerRun) {
      final stateResult = await _store.stateOf(group);
      if (stateResult is Err<GroupDuelState>) {
        return Result.err(stateResult.error);
      }
      final GroupDuelState state = (stateResult as Ok<GroupDuelState>).value;

      final targetResult = _targetOf(
        state: state,
        members: members,
        since: stored.duelsSince,
      );
      if (targetResult is Err<_Target?>) {
        return Result.err(targetResult.error);
      }
      final _Target? target = (targetResult as Ok<_Target?>).value;
      if (target == null) {
        break;
      }
      // Not over yet: nothing to read.
      if (!GroupDuelSchedulePolicy.isDue(day: target.day, now: now)) {
        break;
      }

      final writeResult = await _decide(group: group, target: target, now: now);
      if (writeResult is Err<GroupDuelDayWrite?>) {
        return Result.err(writeResult.error);
      }
      final GroupDuelDayWrite? write =
          (writeResult as Ok<GroupDuelDayWrite?>).value;
      if (write == null) {
        break;
      }

      final saved = await _store.writeDay(write);
      if (saved is Err<void>) {
        // Another run wrote the day first: what is left is its to do.
        if (saved.error.code == 'group_duel.day_exists') {
          break;
        }
        return Result.err(saved.error);
      }
      written++;
    }
    return Result.ok(written);
  }

  /// The next day to decide and the cycle it belongs to, or null when the
  /// group has no cycle to play (fewer than six members).
  Result<_Target?> _targetOf({
    required GroupDuelState state,
    required List<GroupMembership> members,
    DateTime? since,
  }) {
    final GroupDuelCycleState? cycle = state.cycle;
    final DateTime? lastDay = state.lastDay;

    if (cycle != null &&
        !GroupDuelSchedulePolicy.cycleComplete(
          memberCount: cycle.roster.length,
          settledDays: cycle.settledDays,
        )) {
      final DateTime day = lastDay == null || lastDay.isBefore(cycle.startsOn)
          ? cycle.startsOn
          : GroupDuelSchedulePolicy.nextDay(lastDay);
      return Result.ok(
        _Target(
          day: day,
          cycleId: cycle.id,
          roster: cycle.roster,
          settledDays: cycle.settledDays,
        ),
      );
    }

    // No cycle yet, or the newest one is complete: a new cycle begins.
    final DateTime? first = GroupDuelSchedulePolicy.firstDay(
      members: members,
      lastDay: lastDay,
      since: since,
    );
    if (first == null) {
      return const Result.ok(null);
    }
    final List<UserId> roster = GroupDuelSchedulePolicy.rosterOf(
      members: members,
      day: first,
    );
    final idResult = GroupDuelCycleId.tryParse(_ids.newUuid());
    if (idResult is Err<GroupDuelCycleId>) {
      return Result.err(idResult.error);
    }
    final GroupDuelCycleId id = (idResult as Ok<GroupDuelCycleId>).value;
    return Result.ok(
      _Target(
        day: first,
        cycleId: id,
        roster: roster,
        settledDays: 0,
        newCycle: GroupDuelNewCycle(
          id: id,
          cycleNo: (cycle?.cycleNo ?? 0) + 1,
          startsOn: first,
          roster: roster,
        ),
      ),
    );
  }

  /// Reads the matches of [target]'s day and builds what to write, or null
  /// when the day is not ready.
  Future<Result<GroupDuelDayWrite?>> _decide({
    required GroupId group,
    required _Target target,
    required DateTime now,
  }) async {
    final span = await _fixtures.fixturesBetween(
      fromAt: GroupDuelSchedulePolicy.startOf(target.day),
      toAt: GroupDuelSchedulePolicy.endOf(target.day),
    );
    if (span is Err<List<FixtureRef>>) {
      return Result.err(span.error);
    }
    final List<FixtureRef> fixtures = (span as Ok<List<FixtureRef>>).value;

    var settled = const <FixtureRef>[];
    if (fixtures.isNotEmpty) {
      final read = await _settlement.settledAmong(
        fixtures: fixtures,
        players: target.roster,
      );
      if (read is Err<Set<FixtureRef>>) {
        return Result.err(read.error);
      }
      final Set<FixtureRef> done = (read as Ok<Set<FixtureRef>>).value;
      settled = <FixtureRef>[
        for (final FixtureRef fixture in fixtures)
          if (done.contains(fixture)) fixture,
      ];
    }

    final readiness = GroupDuelSchedulePolicy.readiness(
      day: target.day,
      now: now,
      fixtures: fixtures.length,
      settledFixtures: settled.length,
    );
    if (readiness is Err<GroupDuelDayReadiness>) {
      return Result.err(readiness.error);
    }
    final GroupDuelDayReadiness verdict =
        (readiness as Ok<GroupDuelDayReadiness>).value;

    if (verdict == GroupDuelDayReadiness.wait) {
      return const Result.ok(null);
    }
    final dayIdResult = GroupDuelDayId.tryParse(_ids.newUuid());
    if (dayIdResult is Err<GroupDuelDayId>) {
      return Result.err(dayIdResult.error);
    }
    final GroupDuelDayId dayId = (dayIdResult as Ok<GroupDuelDayId>).value;

    if (verdict == GroupDuelDayReadiness.cancel) {
      return Result.ok(
        GroupDuelDayWrite(
          groupId: group,
          cycleId: target.cycleId,
          dayId: dayId,
          day: target.day,
          status: GroupDuelDayStatus.cancelled,
          newCycle: target.newCycle,
        ),
      );
    }
    return _play(group: group, target: target, dayId: dayId, settled: settled);
  }

  /// The settled day: who meets whom, the points of each and the result.
  Future<Result<GroupDuelDayWrite?>> _play({
    required GroupId group,
    required _Target target,
    required GroupDuelDayId dayId,
    required List<FixtureRef> settled,
  }) async {
    final totals = await _totals.totalsByUser(settled);
    if (totals is Err<List<WeekPlayerTotals>>) {
      return Result.err(totals.error);
    }
    final Map<String, int> points = <String, int>{
      for (final WeekPlayerTotals line
          in (totals as Ok<List<WeekPlayerTotals>>).value)
        line.userId.value: line.totalPoints,
    };

    final plan = GroupDuelPairingPolicy.dayOf(
      members: target.roster,
      dayIndex: target.settledDays,
    );
    if (plan is Err<GroupDuelDay>) {
      return Result.err(plan.error);
    }
    final GroupDuelDay day = (plan as Ok<GroupDuelDay>).value;

    final pairs = <GroupDuelPairWrite>[];
    for (final GroupDuelPair pair in day.pairs) {
      final int firstPoints = points[pair.first.value] ?? 0;
      final int secondPoints = points[pair.second.value] ?? 0;
      final decided = GroupDuelOutcomePolicy.decide(
        firstPoints: firstPoints,
        secondPoints: secondPoints,
      );
      if (decided is Err<GroupDuelResult>) {
        return Result.err(decided.error);
      }
      pairs.add(
        GroupDuelPairWrite(
          first: pair.first,
          second: pair.second,
          firstPoints: firstPoints,
          secondPoints: secondPoints,
          result: (decided as Ok<GroupDuelResult>).value,
        ),
      );
    }

    return Result.ok(
      GroupDuelDayWrite(
        groupId: group,
        cycleId: target.cycleId,
        dayId: dayId,
        day: target.day,
        status: GroupDuelDayStatus.settled,
        newCycle: target.newCycle,
        dayNo: target.settledDays,
        resting: day.resting,
        pairs: List<GroupDuelPairWrite>.unmodifiable(pairs),
      ),
    );
  }
}

/// The day to decide next, and the cycle it belongs to.
final class _Target {
  const _Target({
    required this.day,
    required this.cycleId,
    required this.roster,
    required this.settledDays,
    this.newCycle,
  });

  final DateTime day;
  final GroupDuelCycleId cycleId;
  final List<UserId> roster;

  /// How many days of the cycle are settled; the number a settled day takes.
  final int settledDays;

  /// Set when the day opens a cycle that is not written yet.
  final GroupDuelNewCycle? newCycle;
}
