/// The scheduler's seating of new players (NK277, migration 0213; NK388,
/// migration 0229).
library;

import 'package:application/src/common/id_generator.dart';
import 'package:application/src/football_data/provider_sync_rules.dart'
    show riyadhDayOf;
import 'package:application/src/gamification/h2h_cycle.dart';
import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_newcomer_store.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// What one run of [SeatH2hNewcomers] did.
final class H2hNewcomersRun {
  /// Creates a report.
  const H2hNewcomersRun({this.seated = 0, this.opened = 0});

  /// Players seated.
  final int seated;

  /// Groups opened, playing at once.
  final int opened;
}

/// Use-case: seats the new players of the head-to-head month open now
/// (decided by the owner on 2026-11-14 and, for where, on 2026-11-30;
/// December 2026 on).
///
/// * **Who.** A player with no seat in the month who made a prediction on
///   a real match since the month was drawn, his account neither suspended
///   nor hidden ([H2hNewcomerStore.newcomersOf]): he joins at his first
///   real prediction, not at registration. And a player of the last group
///   who left his seat for absence (the group of the absent): he comes back
///   at his first real prediction after he left. First prediction first.
/// * **Where (NK388).** A group that plays, from the first round that has
///   not started: the oldest seat an absent player left, else the lowest
///   free seat of the last extra group ([H2hNewcomerStore.openSeatOf]),
///   never in a group he held a seat in this month; with none, a new extra
///   group of twenty seats is opened and plays at once with him. No
///   waiting group. No round before his counts against him.
/// * **When not.** November 2026 and every earlier month (their rules stay
///   as they were), a month not drawn, a pilot, a month judged, and once
///   the month's last round has started: nobody joins a month that has no
///   round left; he joins the next month at his next prediction after its
///   draw.
///
/// Never throws. A seat the database refuses (taken meanwhile by another
/// run, a round that started meanwhile) is skipped and tried again on the
/// next run; a freeze by the owner stops the run with
/// `h2h.newcomers_frozen`.
final class SeatH2hNewcomers {
  /// Creates the use-case over its collaborators.
  SeatH2hNewcomers({
    required H2hNewcomerStore newcomers,
    required H2hLeagueStore leagues,
    required H2hRoundStore rounds,
    required IdGenerator idGenerator,
    bool enabled = true,
  }) : _newcomers = newcomers,
       _leagues = leagues,
       _rounds = rounds,
       _ids = idGenerator,
       _enabled = enabled;

  final H2hNewcomerStore _newcomers;
  final H2hLeagueStore _leagues;
  final H2hRoundStore _rounds;
  final IdGenerator _ids;

  /// False when the host turned it off (`NUKHBA_H2H_NEWCOMERS=off`): the
  /// run does nothing at all.
  final bool _enabled;

  /// Seats the month's new players as of [now].
  Future<Result<H2hNewcomersRun>> call({required DateTime now}) async {
    if (!_enabled) {
      return const Result.ok(H2hNewcomersRun());
    }
    // NK279: a league still playing past its month's end seats its new
    // players as before its end.
    final cycleResult = await h2hCycleOf(
      leagues: _leagues,
      rounds: _rounds,
      day: riyadhDayOf(now.toUtc()),
    );
    if (cycleResult is Err<DateTime>) {
      return Result.err(cycleResult.error);
    }
    final month = (cycleResult as Ok<DateTime>).value;
    if (!H2hLeaguePolicy.usesDecemberRules(month)) {
      return const Result.ok(H2hNewcomersRun());
    }
    final infoResult = await _leagues.monthOf(month);
    if (infoResult is Err<H2hMonthInfo?>) {
      return Result.err(infoResult.error);
    }
    final info = (infoResult as Ok<H2hMonthInfo?>).value;
    if (info == null || info.isPilot) {
      return const Result.ok(H2hNewcomersRun());
    }
    final closedResult = await _leagues.isClosed(month);
    if (closedResult is Err<bool>) {
      return Result.err(closedResult.error);
    }
    if ((closedResult as Ok<bool>).value) {
      return const Result.ok(H2hNewcomersRun());
    }

    final roundsResult = await _rounds.roundsOf(month);
    if (roundsResult is Err<List<H2hRound>>) {
      return Result.err(roundsResult.error);
    }
    var lastStarted = 0;
    for (final round in (roundsResult as Ok<List<H2hRound>>).value) {
      if (round.locked && round.number > lastStarted) {
        lastStarted = round.number;
      }
    }
    if (lastStarted >= H2hLeaguePolicy.maxRounds) {
      return const Result.ok(H2hNewcomersRun());
    }

    final listResult = await _newcomers.newcomersOf(month);
    if (listResult is Err<List<UserId>>) {
      return Result.err(listResult.error);
    }
    final players = (listResult as Ok<List<UserId>>).value;

    var seated = 0;
    var opened = 0;
    for (final player in players) {
      // NK388_06: a seat of a group that plays, else a new group.
      final seatResult = await _newcomers.openSeatOf(month, player);
      if (seatResult is Err<H2hOpenSeat?>) {
        return Result.err(seatResult.error);
      }
      var seat = (seatResult as Ok<H2hOpenSeat?>).value;
      if (seat == null) {
        final indexResult = await _newcomers.nextExtraIndexOf(month);
        if (indexResult is Err<int>) {
          return Result.err(indexResult.error);
        }
        final idResult = H2hLeagueId.tryParse(_ids.newUuid());
        if (idResult is Err<H2hLeagueId>) {
          return Result.err(idResult.error);
        }
        final leagueId = (idResult as Ok<H2hLeagueId>).value;
        final openResult = await _newcomers.openGroup(
          monthStart: month,
          leagueId: leagueId,
          groupIndex: (indexResult as Ok<int>).value,
        );
        if (openResult is Err<void>) {
          return Result.err(openResult.error);
        }
        opened++;
        seat = H2hOpenSeat(leagueId: leagueId, slot: 0);
      }
      final seatedResult = await _newcomers.seatLate(
        monthStart: month,
        leagueId: seat.leagueId,
        userId: player,
        slot: seat.slot,
        fromRound: lastStarted + 1,
      );
      if (seatedResult is Err<void>) {
        if (seatedResult.error.code == 'h2h.newcomer_refused') {
          continue;
        }
        return Result.err(seatedResult.error);
      }
      seated++;
    }
    return Result.ok(H2hNewcomersRun(seated: seated, opened: opened));
  }
}
