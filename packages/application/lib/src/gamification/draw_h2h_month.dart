import 'package:application/src/common/id_generator.dart';
import 'package:application/src/football_data/provider_sync_rules.dart'
    show riyadhDayOf;
import 'package:application/src/gamification/ports/h2h_control_store.dart';
import 'package:application/src/gamification/ports/h2h_draw_source.dart';
import 'package:application/src/gamification/h2h_promotions.dart';
import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: draws the head-to-head month that is open now (migration 0100).
///
/// **Once, on the month's first night.** The draw writes every group and
/// seat of the month and the month row in one transaction; a month that has
/// its row is never drawn again. Run by the scheduler after
/// `CloseH2hMonth`, so last month's standings exist before this month is
/// seated.
///
/// **Who.** The first public month (`H2hLeaguePolicy.firstMonth`), and any
/// month that follows a month with no draw or a pilot month, is SEEDED: the
/// players who predicted on five days of the month before, fewest matches
/// missed first, then points, then exact scorelines (NK182, 2026-10-31).
/// From November 2026 the first 80 are dealt into four even elite groups
/// and the rest into extra groups of twenty (`H2hLeaguePolicy.eliteDraw`);
/// before it they were cut twenty to a division. A month of the elite draw
/// that carries is dealt by `eliteDraw` in the order its judged month
/// wrote (`next_order`, NK275), the new players last; a month judged
/// before that order existed waits undrawn (`h2h.elite_carry_pending`).
/// **NK352, December 2026 on: no carry.** Once last month is judged, every
/// player who predicted on enough days of it is drawn afresh, in the order
/// above (fewest missed, points, right outcomes, exact scorelines, the id),
/// into eight even groups of twenty (`H2hLeaguePolicy.eliteGroupsOf`, NK353_01); last
/// month's standings decide nothing, there is no moving up or down.
/// **NK384, owner 2026-11-30:** everyone after the first 160 goes into the
/// extra groups from المجموعة 9, twenty at a time, in the same order; when
/// what is left over after the groups of twenty fits two more seats to a
/// group, it is shared out over them (88 left: four groups of 22), else the
/// last group waits for its twentieth player (`H2hLeaguePolicy.eliteDraw`).
/// Every other month CARRIES: the members
/// last month's events sent on, in their next division, then the new
/// players who predicted on five days, at the end. A carrying month waits
/// until last month is judged; until then the run draws nothing.
///
/// **Before the league opens** nothing is drawn here: the pilot month is
/// started by an admin (`StartH2hPilot`).
///
/// **The admin's settings (0101)**, when [controls] is given: the days
/// of predictions that put a player into the draw are the settings'
/// `min_active_days` (five by default); unreadable settings draw nothing
/// and the next run tries again.
///
/// Never throws; returns a typed [Result] with the number of seats drawn.
final class DrawH2hMonth {
  /// Creates the use-case over its collaborators.
  const DrawH2hMonth({
    required H2hLeagueStore leagues,
    required H2hDrawSource source,
    required IdGenerator idGenerator,
    H2hControlStore? controls,
    H2hRoundStore? rounds,
    H2hSheetReader? sheets,
    bool waitingGroups = true,
  }) : _leagues = leagues,
       _rounds = rounds,
       _sheets = sheets,
       _source = source,
       _ids = idGenerator,
       _controls = controls,
       _waitingGroups = waitingGroups;

  final H2hLeagueStore _leagues;
  final H2hDrawSource _source;
  final IdGenerator _ids;
  final H2hControlStore? _controls;

  /// Season plan: with these two, last month's groups past 16 give their
  /// cup seats.
  final H2hRoundStore? _rounds;
  final H2hSheetReader? _sheets;

  /// NK277: false when the host turned new players off
  /// (`NUKHBA_H2H_NEWCOMERS=off`): the draw cuts its last group as before
  /// script 277, with no waiting group.
  final bool _waitingGroups;

  /// Draws the month containing [now] if it is due and not drawn yet.
  Future<Result<int>> call({required DateTime now}) async {
    final month = H2hLeaguePolicy.monthStartOf(riyadhDayOf(now));
    if (month.isBefore(H2hLeaguePolicy.firstMonth)) {
      return const Result.ok(0);
    }

    final drawnResult = await _leagues.monthOf(month);
    if (drawnResult is Err<H2hMonthInfo?>) {
      return Result.err(drawnResult.error);
    }
    if ((drawnResult as Ok<H2hMonthInfo?>).value != null) {
      return const Result.ok(0);
    }

    final previous = H2hLeaguePolicy.previousMonthOf(month);
    final previousResult = await _leagues.monthOf(previous);
    if (previousResult is Err<H2hMonthInfo?>) {
      return Result.err(previousResult.error);
    }
    final previousInfo = (previousResult as Ok<H2hMonthInfo?>).value;

    var minActiveDays = H2hLeaguePolicy.minActiveDays;
    final controls = _controls;
    if (controls != null) {
      final settings = await controls.settings();
      if (settings is Err<H2hSettings>) {
        return Result.err(settings.error);
      }
      minActiveDays = (settings as Ok<H2hSettings>).value.minActiveDays;
    }

    final activeResult = await _source.activeOrder(
      monthStart: previous,
      minActiveDays: minActiveDays,
    );
    if (activeResult is Err<List<UserId>>) {
      return Result.err(activeResult.error);
    }
    final active = (activeResult as Ok<List<UserId>>).value;

    final seeded =
        month == H2hLeaguePolicy.firstMonth ||
        previousInfo == null ||
        previousInfo.isPilot;

    final List<UserId> order;
    if (seeded) {
      order = active;
    } else {
      final closedResult = await _leagues.isClosed(previous);
      if (closedResult is Err<bool>) {
        return Result.err(closedResult.error);
      }
      if (!(closedResult as Ok<bool>).value) {
        // Last month is not judged yet: its standings decide this draw.
        return const Result.ok(0);
      }
      if (H2hLeaguePolicy.usesDecemberRules(month)) {
        // NK352A_01: from December 2026 nobody is carried: everyone who
        // is active is drawn afresh, in the source's order.
        var guaranteed = const <UserId>{};
        final rounds = _rounds;
        final sheets = _sheets;
        if (H2hSeasonPlan.appliesTo(previous) &&
            rounds != null &&
            sheets != null) {
          final promoted = await h2hPromotedFrom(
            leagues: _leagues,
            rounds: rounds,
            sheets: sheets,
            month: previous,
          );
          if (promoted is Err<Set<UserId>>) {
            return Result.err(promoted.error);
          }
          guaranteed = (promoted as Ok<Set<UserId>>).value;
        }
        return drawInto(
          leagues: _leagues,
          ids: _ids,
          monthStart: month,
          isPilot: false,
          order: active,
          guaranteed: guaranteed,
          waitingGroups: _waitingGroups,
        );
      }
      final carriedResult = await _source.carriedFrom(previous);
      if (carriedResult is Err<List<H2hCarry>>) {
        return Result.err(carriedResult.error);
      }
      final stored = (carriedResult as Ok<List<H2hCarry>>).value;
      final elite = H2hLeaguePolicy.usesEliteDraw(month);
      if (elite && stored.any((c) => c.order == null)) {
        // NK275: an elite month is dealt in the order its judged month
        // wrote (H2hEliteCarry). A month judged before that order
        // existed has none: it waits undrawn -- a draw is never
        // repeated -- and the scheduler reports why on every run.
        return const Result.err(
          AppError.invariant(
            'h2h.elite_carry_pending',
            'The judged month carries no drawing order for the elite',
          ),
        );
      }
      final carried = List<H2hCarry>.of(stored)
        ..sort(elite ? _compareOrder : _compareCarry);
      final carriedIds = <UserId>{for (final c in carried) c.userId};
      order = <UserId>[
        for (final c in carried) c.userId,
        for (final userId in active)
          if (!carriedIds.contains(userId)) userId,
      ];
    }

    return drawInto(
      leagues: _leagues,
      ids: _ids,
      monthStart: month,
      isPilot: false,
      order: order,
      waitingGroups: _waitingGroups,
    );
  }

  /// Cuts [order] into divisions, splits them into groups and stores them
  /// for [monthStart]. Shared with `StartH2hPilot`.
  static Future<Result<int>> drawInto({
    required H2hLeagueStore leagues,
    required IdGenerator ids,
    required DateTime monthStart,
    required bool isPilot,
    required List<UserId> order,
    bool waitingGroups = true,
    Set<UserId> guaranteed = const <UserId>{},
  }) async {
    // NK182: from November 2026, four even elite groups of the first 80,
    // then extra groups of twenty (`H2hLeaguePolicy.eliteDraw`).
    // NK277: from December 2026 the last extra group, under twenty, waits
    // for its twentieth player instead of playing.
    // NK352: from December 2026 even groups of the first division
    // (`H2hLeaguePolicy.eliteGroupsOf`; NK353_01: eight, the first 160).
    // NK384_01 (owner, 2026-11-30): from December 2026 the players the
    // eight groups have no seat for are shared out over the extra groups
    // 9, 10, 11 ... up to 22 seats each (`absorbRest`), whether or not new
    // players are on: it is how many seats a group has, not who waits.
    final planned = H2hSeasonPlan.appliesTo(monthStart);
    final groups = planned
        ? H2hSeasonPlan.draw(order, guaranteed: guaranteed)
        : H2hLeaguePolicy.usesEliteDraw(monthStart)
        ? H2hLeaguePolicy.eliteDraw(
            order,
            eliteGroupCount: H2hLeaguePolicy.eliteGroupsOf(monthStart),
            // NK385_01 (owner, 2026-11-30): from December 2026 the players
            // after the eight groups are dealt over the extra groups like a
            // snake, twenty to a group, the last one with what is left; it
            // plays at once and never waits. It replaces the waiting last
            // group (NK277) and the groups of 22 (NK384_01).
            snakeRest: H2hLeaguePolicy.usesDecemberRules(monthStart),
          )
        : H2hLeaguePolicy.draw(H2hLeaguePolicy.cut(order));
    final drawn = <H2hDrawnGroup>[];
    for (final group in groups) {
      final idResult = H2hLeagueId.tryParse(ids.newUuid());
      if (idResult is Err<H2hLeagueId>) {
        return Result.err(idResult.error);
      }
      drawn.add(
        H2hDrawnGroup(
          leagueId: (idResult as Ok<H2hLeagueId>).value,
          group: group,
        ),
      );
    }
    return leagues.draw(
      monthStart: monthStart,
      isPilot: isPilot,
      groups: drawn,
      capacity: planned
          ? H2hSeasonPlan.groupSize
          : H2hLeaguePolicy.groupCapacity,
    );
  }

  /// NK275: the elite month's drawing order, as its judged month wrote.
  static int _compareOrder(H2hCarry a, H2hCarry b) =>
      (a.order ?? 0).compareTo(b.order ?? 0);

  static int _compareCarry(H2hCarry a, H2hCarry b) {
    final byNext = a.nextDivision.level.compareTo(b.nextDivision.level);
    if (byNext != 0) {
      return byNext;
    }
    final byDivision = a.division.level.compareTo(b.division.level);
    if (byDivision != 0) {
      return byDivision;
    }
    final byRank = a.rank.compareTo(b.rank);
    if (byRank != 0) {
      return byRank;
    }
    return a.userId.value.compareTo(b.userId.value);
  }
}
