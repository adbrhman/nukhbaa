import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/h2h_month_book.dart';
import 'package:application/src/gamification/h2h_promotions.dart';
import 'package:application/src/gamification/ports/gamification_event_sink.dart';
import 'package:application/src/gamification/ports/h2h_control_store.dart';
import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_outcome_reader.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: judges the head-to-head months that have ended (migration
/// 0100).
///
/// For every group of an ended month it reads the sheet, builds the table
/// over the month's played rounds (`H2hLeaguePolicy.table` and `order`),
/// judges the month (`H2hLeaguePolicy.monthEnd`, with the players who
/// predicted on five days as the eligible set) and writes one
/// `h2h_league_finished` event per member. The events ARE the result; the
/// next draw reads them.
///
/// **When.** The oldest unclosed month first. A month is due [grace] after
/// it ended (Riyadh midnight), and once every locked round is settled -- or,
/// if a result never arrives, [settleWait] after it ended: an unscored
/// fixture then counts for nobody.
///
/// **A pilot month** is closed without events: its results decide nothing.
///
/// **The admin's settings (0101)**, when [controls] is given: the days of
/// predictions that keep a player in the league are the settings'
/// `min_active_days` (five by default); unreadable settings leave the
/// month open for the next run.
///
/// **A month of the elite draw** (NK275, owner 2026-11-14) is not
/// judged by the divisions' ladder: `H2hEliteCarry` sends the last
/// three of each elite group down, fills the elite from groups 5 and 6
/// by commitment (absences, predictions, exact scorelines, right
/// outcomes from [outcomes], points), moves five down and five up
/// between the extra groups, and each event carries `next_order`, the
/// place in the next month's drawing order.
///
/// **A month from December 2026 (NK352B, owner 2026-11-27)** carries
/// nobody: the even groups (NK353_01) are drawn afresh every month, so no one is
/// sent up or down and no `next_order` is written. Each member's event is
/// `held` (his own group's division as `next_division`) or, when he
/// predicted on too few days to be drawn, `out`; `reason` is `not_counted`
/// for a late group and `active_days` for a player who is out. [outcomes]
/// is not read for such a month.
///
/// **The season plan (January 2027 on).** The first two of a group past 16
/// who take a cup seat next month (`h2hPromotedFrom`, the rule the next
/// draw uses) finish `promoted` with the reason `table`.
///
/// **Past the month's end (NK279, owner 2026-11-14).** From December 2026 a
/// league plays its 19 rounds even after its month's end: until it has them
/// it is not judged (later months wait behind it), and it is due [grace]
/// after the later of the month's end and its 19th round's day. With
/// [cycleOverrun] false (the host's `NUKHBA_H2H_CYCLE_OVERRUN=off`) every
/// month is due at its end, as before.
///
/// **Idempotent.** Each event is keyed on the user and the month; the month
/// is marked closed only after every event was recorded, so a failure half
/// way leaves it open and the next run repeats it harmlessly.
///
/// Never throws; returns a typed [Result] with the number of months closed.
final class CloseH2hMonth {
  /// Creates the use-case over its collaborators.
  const CloseH2hMonth({
    required H2hLeagueStore leagues,
    required H2hRoundStore rounds,
    required H2hSheetReader sheets,
    required GamificationEventSink events,
    required IdGenerator idGenerator,
    H2hControlStore? controls,
    H2hOutcomeReader? outcomes,
    this.grace = const Duration(hours: 3),
    this.settleWait = const Duration(days: 3),
    this.maxMonthsPerRun = 3,
    this.cycleOverrun = true,
  }) : _leagues = leagues,
       _rounds = rounds,
       _sheets = sheets,
       _events = events,
       _ids = idGenerator,
       _controls = controls,
       _outcomes = outcomes;

  final H2hLeagueStore _leagues;
  final H2hRoundStore _rounds;
  final H2hSheetReader _sheets;
  final GamificationEventSink _events;
  final IdGenerator _ids;
  final H2hControlStore? _controls;

  /// The right outcomes of a month (NK275); null counts none.
  final H2hOutcomeReader? _outcomes;

  /// How long a month must have been over before it is judged.
  final Duration grace;

  /// How long to wait for the last results before judging without them.
  final Duration settleWait;

  /// The most months a single run closes.
  final int maxMonthsPerRun;

  /// NK279: false when the host turned it off
  /// (`NUKHBA_H2H_CYCLE_OVERRUN=off`): a month is due at its end, as before.
  final bool cycleOverrun;

  /// Riyadh is UTC+3 all year, with no daylight saving.
  static const Duration _riyadhOffset = Duration(hours: 3);

  /// Closes what is due as of [now]; returns how many months it closed.
  Future<Result<int>> call({required DateTime now}) async {
    final instant = now.toUtc();
    var closed = 0;
    while (closed < maxMonthsPerRun) {
      final nextResult = await _leagues.nextUnclosedMonth();
      if (nextResult is Err<DateTime?>) {
        return Result.err(nextResult.error);
      }
      final month = (nextResult as Ok<DateTime?>).value;
      if (month == null) {
        break;
      }
      final endResult = await _endOf(month);
      if (endResult is Err<DateTime?>) {
        return Result.err(endResult.error);
      }
      final endsAt = (endResult as Ok<DateTime?>).value;
      if (endsAt == null || instant.isBefore(endsAt.add(grace))) {
        // Not over yet (null: its league still plays its 19 rounds, NK279);
        // later months wait behind it.
        break;
      }
      final monthResult = await _closeMonth(
        month: month,
        endsAt: endsAt,
        mayWait: instant.isBefore(endsAt.add(settleWait)),
      );
      if (monthResult is Err<bool>) {
        return Result.err(monthResult.error);
      }
      if (!(monthResult as Ok<bool>).value) {
        // Still waiting for results; later months wait behind it.
        break;
      }
      closed++;
    }
    return Result.ok(closed);
  }

  /// When [month]'s league ended, as a UTC instant: its month's end, or
  /// from December 2026 the end of its 19th round's day when that is later
  /// (NK279); null while it has fewer than 19 rounds. A pilot, a month not
  /// drawn, and every month with [cycleOverrun] off end with their month.
  Future<Result<DateTime?>> _endOf(DateTime month) async {
    final monthEnd = H2hLeaguePolicy.monthEndOf(month).subtract(_riyadhOffset);
    if (!cycleOverrun || !H2hLeaguePolicy.usesDecemberRules(month)) {
      return Result.ok(monthEnd);
    }
    final infoResult = await _leagues.monthOf(month);
    if (infoResult is Err<H2hMonthInfo?>) {
      return Result.err(infoResult.error);
    }
    final info = (infoResult as Ok<H2hMonthInfo?>).value;
    if (info == null || info.isPilot) {
      return Result.ok(monthEnd);
    }
    final roundsResult = await _rounds.roundsOf(month);
    if (roundsResult is Err<List<H2hRound>>) {
      return Result.err(roundsResult.error);
    }
    final rounds = (roundsResult as Ok<List<H2hRound>>).value;
    if (rounds.length < H2hLeaguePolicy.maxRounds) {
      return const Result.ok(null);
    }
    var lastDay = rounds.first.day;
    for (final round in rounds) {
      if (round.day.isAfter(lastDay)) {
        lastDay = round.day;
      }
    }
    final leagueEnd = lastDay
        .add(const Duration(days: 1))
        .subtract(_riyadhOffset);
    return Result.ok(leagueEnd.isAfter(monthEnd) ? leagueEnd : monthEnd);
  }

  /// Judges [month]; Ok(false) when it must wait for results.
  Future<Result<bool>> _closeMonth({
    required DateTime month,
    required DateTime endsAt,
    required bool mayWait,
  }) async {
    final infoResult = await _leagues.monthOf(month);
    if (infoResult is Err<H2hMonthInfo?>) {
      return Result.err(infoResult.error);
    }
    final info = (infoResult as Ok<H2hMonthInfo?>).value;

    final roundsResult = await _rounds.roundsOf(month);
    if (roundsResult is Err<List<H2hRound>>) {
      return Result.err(roundsResult.error);
    }
    final rounds = (roundsResult as Ok<List<H2hRound>>).value;

    final groupsResult = await _leagues.groupsOf(month);
    if (groupsResult is Err<List<H2hGroupRef>>) {
      return Result.err(groupsResult.error);
    }
    final groups = (groupsResult as Ok<List<H2hGroupRef>>).value;

    final results = <H2hGroupResult>[];
    final eliteGroups = <H2hEliteGroup>[];
    final leagueOf = <UserId, H2hLeagueId>{};
    var members = 0;
    final sheets = <H2hLeagueId, H2hGroupSheet>{};
    final playedOf = <H2hLeagueId, List<H2hRoundRef>>{};
    for (final group in groups) {
      final sheetResult = await _sheets.sheetOf(
        leagueId: group.leagueId,
        rounds: rounds,
      );
      if (sheetResult is Err<H2hGroupSheet>) {
        return Result.err(sheetResult.error);
      }
      final sheet = (sheetResult as Ok<H2hGroupSheet>).value;
      final played = <H2hRoundRef>[];
      for (final round in rounds) {
        if (!round.locked || sheet.voidRounds.contains(round.number)) {
          continue;
        }
        if (!sheet.settledRounds.contains(round.number) && mayWait) {
          return const Result.ok(false);
        }
        played.add(round.ref);
      }
      sheets[group.leagueId] = sheet;
      playedOf[group.leagueId] = played;
    }
    // NK183: with a seat swap in the month, a group is judged on the
    // players who hold its seats at the end, each with his whole month.
    final book = sheets.values.any(h2hSheetHasSwaps)
        ? H2hMonthBook.of(groups: groups, sheets: sheets, monthStart: month)
        : null;
    for (final group in groups) {
      final sheet = sheets[group.leagueId]!;
      final played = playedOf[group.leagueId]!;
      final placings = book != null
          ? book.placingsOf(group.leagueId, played)
          : H2hLeaguePolicy.order(
              H2hLeaguePolicy.table(
                standIns: H2hLeaguePolicy.usesStandIns(
                  monthStart: month,
                  division: group.division,
                  groupIndex: group.groupIndex,
                ),
                capacity: group.capacity,
                members: sheet.members,
                rounds: played,
                scores: sheet.scores,
                turns: sheet.turns,
              ),
            );
      results.add(H2hGroupResult(division: group.division, placings: placings));
      eliteGroups.add(
        H2hEliteGroup(
          division: group.division,
          groupIndex: group.groupIndex,
          placings: placings,
          // NK277: from December 2026 a group that started with fewer than
          // seven rounds left, or never started, takes no part.
          counted:
              !H2hLeaguePolicy.usesDecemberRules(month) ||
              group.division == H2hLeaguePolicy.eliteDivision ||
              H2hLeaguePolicy.countsForMovement(
                H2hLeaguePolicy.groupStartOf(sheet.members),
              ),
        ),
      );
      final current = book != null ? h2hCurrentMembers(sheet) : sheet.members;
      for (final member in current) {
        leagueOf[member.userId] = group.leagueId;
      }
      members += current.length;
    }

    if (info == null || info.isPilot) {
      final marked = await _leagues.markClosed(
        monthStart: month,
        memberCount: members,
      );
      if (marked is Err<void>) {
        return Result.err(marked.error);
      }
      return const Result.ok(true);
    }

    var minActiveDays = H2hLeaguePolicy.minActiveDays;
    final controls = _controls;
    if (controls != null) {
      final settings = await controls.settings();
      if (settings is Err<H2hSettings>) {
        return Result.err(settings.error);
      }
      minActiveDays = (settings as Ok<H2hSettings>).value.minActiveDays;
    }

    final activeResult = await _sheets.activeDaysOf(month);
    if (activeResult is Err<Map<UserId, int>>) {
      return Result.err(activeResult.error);
    }
    final eligible = <UserId>{
      for (final entry in (activeResult as Ok<Map<UserId, int>>).value.entries)
        if (entry.value >= minActiveDays) entry.key,
    };

    // NK275: a month of the elite draw carries by the owner's rules of
    // 2026-11-14 (H2hEliteCarry); an older month by the ladder.
    final List<
      ({
        H2hPlacing placing,
        H2hDivision division,
        H2hDivision? nextDivision,
        H2hLeagueOutcome outcome,
        int? nextOrder,
        bool counted,
      })
    >
    finishes;
    if (H2hLeaguePolicy.usesDecemberRules(month)) {
      // NK352B: from December 2026 nothing is carried (owner 2026-11-27):
      // the next draw deals every active player afresh, so a finish only
      // says who stays in the draw (held) and who does not (out).
      // NKtg09p: under the season plan the first two of a group past 16
      // take a cup seat; the next draw reads them from this same rule.
      var promoted = const <UserId>{};
      if (H2hSeasonPlan.appliesTo(month)) {
        final found = await h2hPromotedFrom(
          leagues: _leagues,
          rounds: _rounds,
          sheets: _sheets,
          month: month,
        );
        if (found is Err<Set<UserId>>) {
          return Result.err(found.error);
        }
        promoted = (found as Ok<Set<UserId>>).value;
      }
      finishes = [
        for (final group in eliteGroups)
          for (final placing in group.placings)
            (
              placing: placing,
              division: group.division,
              nextDivision: !eligible.contains(placing.standing.userId)
                  ? null
                  : promoted.contains(placing.standing.userId)
                  ? H2hLeaguePolicy.eliteDivision
                  : group.division,
              outcome: !eligible.contains(placing.standing.userId)
                  ? H2hLeagueOutcome.out
                  : promoted.contains(placing.standing.userId)
                  ? H2hLeagueOutcome.promoted
                  : H2hLeagueOutcome.held,
              nextOrder: null,
              counted: group.counted,
            ),
      ];
    } else if (H2hLeaguePolicy.usesEliteDraw(month)) {
      final measured = await _commitmentOf(month, groups, sheets, playedOf);
      if (measured is Err<Map<UserId, H2hCommitment>>) {
        return Result.err(measured.error);
      }
      finishes = [
        for (final f in H2hEliteCarry.next(
          groups: eliteGroups,
          eligible: eligible,
          commitment: (measured as Ok<Map<UserId, H2hCommitment>>).value,
        ))
          (
            placing: f.placing,
            division: f.division,
            nextDivision: f.nextDivision,
            outcome: f.outcome,
            nextOrder: f.nextOrder,
            counted: f.counted,
          ),
      ];
    } else {
      finishes = [
        for (final f in H2hLeaguePolicy.monthEnd(
          groups: results,
          eligible: eligible,
          monthStart: month,
        ))
          (
            placing: f.placing,
            division: f.division,
            nextDivision: f.nextDivision,
            outcome: f.outcome,
            nextOrder: null,
            counted: true,
          ),
      ];
    }
    // NK172_005
    for (final finish in finishes) {
      final standing = finish.placing.standing;
      final leagueId = leagueOf[standing.userId];
      if (leagueId == null) {
        continue;
      }
      final built = GamificationEvent.h2hLeagueFinished(
        id: _ids.newUuid(),
        userId: standing.userId,
        leagueId: leagueId,
        monthStart: month,
        division: finish.division,
        rank: finish.placing.rank,
        leaguePoints: standing.leaguePoints,
        points: standing.pointsFor,
        nextDivision: finish.nextDivision,
        outcome: finish.outcome,
        occurredAt: endsAt,
        nextOrder: finish.nextOrder,
        // NK277: why, from December 2026.
        reason: !H2hLeaguePolicy.usesDecemberRules(month)
            ? null
            : H2hSeasonPlan.appliesTo(month) &&
                  finish.outcome == H2hLeagueOutcome.promoted
            ? 'table'
            : _reasonOf(finish.outcome, counted: finish.counted),
      );
      if (built is Err<GamificationEvent>) {
        return Result.err(built.error);
      }
      final recorded = await _events.record(
        (built as Ok<GamificationEvent>).value,
      );
      if (recorded is Err<void>) {
        return Result.err(recorded.error);
      }
    }

    // After every event, never before: a closed month is never judged again.
    final marked = await _leagues.markClosed(
      monthStart: month,
      memberCount: members,
    );
    if (marked is Err<void>) {
      return Result.err(marked.error);
    }
    return const Result.ok(true);
  }

  /// NK277: the reason a December 2026+ month records with each finish:
  /// `not_counted` for a group that took no part, `commitment` for a move
  /// up, `table` for a move down, `active_days` for a player not carried,
  /// none for a player who stays.
  static String? _reasonOf(H2hLeagueOutcome outcome, {required bool counted}) {
    if (!counted) {
      return outcome == H2hLeagueOutcome.out ? 'active_days' : 'not_counted';
    }
    return switch (outcome) {
      H2hLeagueOutcome.promoted => 'commitment',
      H2hLeagueOutcome.relegated => 'table',
      H2hLeagueOutcome.out => 'active_days',
      H2hLeagueOutcome.held => null,
    };
  }

  /// What each player did in his own rounds of [month] (NK275): the
  /// played rounds of every seat he held, those he predicted nothing in,
  /// his predictions, exact scorelines and points on them, and the right
  /// outcomes read by [_outcomes] (none when it is not wired).
  Future<Result<Map<UserId, H2hCommitment>>> _commitmentOf(
    DateTime month,
    List<H2hGroupRef> groups,
    Map<H2hLeagueId, H2hGroupSheet> sheets,
    Map<H2hLeagueId, List<H2hRoundRef>> playedOf,
  ) async {
    var outcomes = const <UserId, int>{};
    final reader = _outcomes;
    if (reader != null) {
      final read = await reader.outcomesOf(month);
      if (read is Err<Map<UserId, int>>) {
        return Result.err(read.error);
      }
      outcomes = (read as Ok<Map<UserId, int>>).value;
    }
    final absent = <UserId, int>{};
    final predicted = <UserId, int>{};
    final exact = <UserId, int>{};
    final points = <UserId, int>{};
    for (final group in groups) {
      final sheet = sheets[group.leagueId];
      final played = playedOf[group.leagueId];
      if (sheet == null || played == null) {
        continue;
      }
      final scoreOf = <(UserId, int), H2hRoundScore>{
        for (final s in sheet.scores) (s.userId, s.round): s,
      };
      for (final member in sheet.members) {
        final u = member.userId;
        for (final round in played) {
          if (!member.activeIn(round.number)) {
            continue;
          }
          final score = scoreOf[(u, round.number)];
          absent[u] =
              (absent[u] ?? 0) + (score == null || !score.present ? 1 : 0);
          if (score != null) {
            predicted[u] = (predicted[u] ?? 0) + score.predictedCount;
            exact[u] = (exact[u] ?? 0) + score.exactCount;
            points[u] = (points[u] ?? 0) + score.points;
          }
        }
      }
    }
    return Result.ok(<UserId, H2hCommitment>{
      for (final u in absent.keys)
        u: H2hCommitment(
          absentRounds: absent[u] ?? 0,
          predicted: predicted[u] ?? 0,
          exact: exact[u] ?? 0,
          outcomes: outcomes[u] ?? 0,
          points: points[u] ?? 0,
        ),
    });
  }
}
