/// Use-case: the absence rules from January 2027 (NK449c), run by
/// [RunH2hAbsence].
library;

import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/h2h_month_book.dart';
import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_newcomer_store.dart';
import 'package:application/src/gamification/ports/h2h_outcome_reader.dart';
import 'package:application/src/gamification/ports/h2h_reserve_store.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_seat_move_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:application/src/gamification/run_h2h_absence.dart';
import 'package:application/src/notification/ports/push_sender.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The warning of a top group's player who missed one round.
const String h2hJanuaryWarningBody =
    'غبت عن جولة في دوري المواجهات. إن لم تتوقع في الجولة القادمة تهبط إلى '
    'المجموعة 17 فما بعدها.';

/// The warning of a player past group 16 who missed one round.
const String h2hLowerWarningBody =
    'غبت عن جولة في دوري المواجهات. إن لم تتوقع في الجولة القادمة تهبط إلى '
    'مجموعة تلي مجموعتك.';

/// Warns at any hour, and moves inside the hour before the next round. A
/// round 1 absence is moved from round 1 while round 2 has not started.
///
/// A relegated player takes a vacant seat past group 16; when a reserve
/// comes up and there is none, a new last group is opened for him (a full
/// group cannot grow without changing every pairing it already played).
Future<Result<H2hAbsenceRun>> runH2hJanuary({
  required H2hAbsenceState state,
  required H2hLeagueStore leagues,
  required H2hRoundStore rounds,
  required H2hSheetReader sheets,
  required H2hSeatMoveStore moves,
  required H2hReserveStore reserves,
  required H2hNewcomerStore newcomers,
  required H2hOutcomeReader? outcomes,
  required PushSender sender,
  required IdGenerator ids,
  required bool relegate,
  required DateTime now,
}) async {
  final month = state.monthStart;
  final reservesResult = await reserves.reservesOf(month);
  if (reservesResult is Err<List<UserId>>) {
    return Result.err(reservesResult.error);
  }
  final calledResult = await reserves.movesOf(month);
  if (calledResult is Err<List<H2hReserveMove>>) {
    return Result.err(calledResult.error);
  }
  final called = (calledResult as Ok<List<H2hReserveMove>>).value;

  final next = state.nextRound;
  var open = false;
  if (relegate &&
      next != null &&
      next.number >= 2 &&
      next.number <= H2hAbsencePolicy.lastEffectiveRound) {
    final dayResult = await rounds.dayFixtures(next.day);
    if (dayResult is Err<H2hDayFixtures>) {
      return Result.err(dayResult.error);
    }
    final kickoff = (dayResult as Ok<H2hDayFixtures>).value.firstKickoff;
    open =
        kickoff != null &&
        !now.isBefore(kickoff.subtract(H2hAbsencePolicy.relegationLead)) &&
        now.isBefore(kickoff);
  }

  var december = const <UserId, H2hCommitment>{};
  if (open) {
    final read = await _commitmentBefore(
      month,
      leagues: leagues,
      rounds: rounds,
      sheets: sheets,
      outcomes: outcomes,
    );
    if (read is Err<Map<UserId, H2hCommitment>>) {
      return Result.err(read.error);
    }
    december = (read as Ok<Map<UserId, H2hCommitment>>).value;
  }

  final eliteCount = H2hLeaguePolicy.eliteGroupsOf(month);
  int numberOf(H2hDivision division, int groupIndex) =>
      H2hLeaguePolicy.groupNumberOf(
        division: division,
        groupIndex: groupIndex,
        eliteGroupCount: eliteCount,
      );
  int? numberIn(H2hLeagueId leagueId) {
    final group = state.groupOf(leagueId);
    return group == null ? null : numberOf(group.division, group.groupIndex);
  }

  final vacant = <H2hVacantSeat>[];
  for (final group in state.book.groups) {
    final number = numberOf(group.division, group.groupIndex);
    final sheet = state.book.sheets[group.leagueId];
    if (group.division != H2hLeaguePolicy.extraDivision ||
        number <= H2hJanuaryAbsencePolicy.lastTopGroup ||
        sheet == null ||
        sheet.members.any((member) => member.waiting)) {
      continue;
    }
    final taken = {for (final member in h2hCurrentMembers(sheet)) member.slot};
    for (var slot = 0; slot < group.capacity; slot++) {
      if (!taken.contains(slot)) {
        vacant.add(
          H2hVacantSeat(
            leagueId: group.leagueId,
            groupNumber: number,
            slot: slot,
          ),
        );
      }
    }
  }

  final plan = H2hJanuaryPlanner.plan(
    groups: state.playing,
    vacant: vacant,
    reserves: H2hSeasonPlan.reservesIn(month)
        ? (reservesResult as Ok<List<UserId>>).value
        : const <UserId>[],
    counted: state.counted,
    monthStart: month,
    december: december,
    alreadyOut: {...state.relegated, for (final m in called) m.outUser},
    alreadyIn: {...state.promoted, for (final m in called) m.inUser},
    wouldRepeat: (out, seat) => state.wouldRepeat(out, seat, next?.number ?? 1),
  );

  Future<void> push(UserId user, String title, String body) async {
    final tokens = await moves.pushTokensOf(user);
    if (tokens is Ok<List<String>> && tokens.value.isNotEmpty) {
      await sender.send(
        tokens: tokens.value,
        title: title,
        body: body,
        link: PushLink.h2h,
      );
    }
  }

  var warned = 0;
  for (final warning in plan.warnings) {
    final recorded = await moves.recordWarning(
      roundId: warning.round.roundId,
      userId: warning.seat.userId,
    );
    if (recorded is Err<bool>) {
      return Result.err(recorded.error);
    }
    if ((recorded as Ok<bool>).value) {
      warned++;
      final warnedIn = numberIn(warning.seat.leagueId);
      await push(
        warning.seat.userId,
        RunH2hAbsence.warningTitle,
        warnedIn != null && warnedIn > H2hSeasonPlan.cupGroups
            ? h2hLowerWarningBody
            : h2hJanuaryWarningBody,
      );
    }
  }
  if (!open || next == null) {
    return Result.ok(H2hAbsenceRun(warned: warned));
  }

  var moved = 0;
  H2hLeagueId? opened;
  int? openedNumber;
  var openedSlot = 0;
  for (final planned in plan.moves) {
    final opening = planned.verdict == H2hJanuaryVerdict.relegateOpening;
    final fromRound = opening && next.number == 2 ? 1 : next.number;
    final absent = [
      for (final r in planned.absentRounds)
        (month: r.monthStart, round: r.number),
    ];
    final substituteSeat = planned.substituteSeat;
    var downNumber = numberIn(planned.downLeagueId);
    final Result<void> stored;
    if (substituteSeat == null) {
      var downLeague = planned.downLeagueId;
      var downSlot = planned.downSlot;
      if (downSlot == null) {
        if (opened == null) {
          final index = await newcomers.nextExtraIndexOf(month);
          if (index is Err<int>) {
            return Result.err(index.error);
          }
          final id = H2hLeagueId.tryParse(ids.newUuid());
          if (id is Err<H2hLeagueId>) {
            return Result.err(id.error);
          }
          final leagueId = (id as Ok<H2hLeagueId>).value;
          final groupIndex = (index as Ok<int>).value;
          final made = await newcomers.openGroup(
            monthStart: month,
            leagueId: leagueId,
            groupIndex: groupIndex,
          );
          if (made is Err<void>) {
            return Result.err(made.error);
          }
          opened = leagueId;
          openedNumber = numberOf(H2hLeaguePolicy.extraDivision, groupIndex);
        }
        downLeague = opened;
        downSlot = openedSlot++;
        downNumber = openedNumber;
      }
      stored = await reserves.recordMove(
        move: H2hReserveMove(
          id: ids.newUuid(),
          monthStart: month,
          fromRound: fromRound,
          outUser: planned.out,
          inUser: planned.substitute,
          leagueId: planned.topSeat.leagueId,
          slot: planned.topSeat.slot,
          landing: (leagueId: downLeague, slot: downSlot),
          absentRounds: absent,
          createdAt: now,
        ),
        logId: ids.newUuid(),
      );
    } else {
      stored = await moves.recordMove(
        move: H2hSeatMove(
          id: ids.newUuid(),
          monthStart: month,
          fromRound: fromRound,
          kind: H2hSeatMoveKind.absence,
          outUser: planned.out,
          inUser: planned.substitute,
          eliteLeagueId: planned.topSeat.leagueId,
          eliteSlot: planned.topSeat.slot,
          extraLeagueId: substituteSeat.leagueId,
          extraSlot: substituteSeat.slot,
          absentRounds: absent,
          facts: null,
          reason: null,
          decidedBy: null,
          createdAt: now,
        ),
        logId: ids.newUuid(),
      );
    }
    if (stored is Err<void>) {
      if (stored.error.code == 'h2h.move_refused') {
        continue;
      }
      return Result.err(stored.error);
    }
    moved++;
    final record =
        H2hLeaguePolicy.seatKeepsRecord(day: month, fromRound: fromRound)
        ? 'وتأخذ نقاط المقعد الذي انتقلت إليه.'
        : 'ونقاطك معك.';
    final why = opening ? 'غبت عن الجولة الأولى' : 'غبت عن جولتين متتاليتين';
    await push(
      planned.out,
      RunH2hAbsence.relegatedTitle,
      '$why فانتقلت إلى المجموعة $downNumber من الجولة $fromRound، $record',
    );
    final topNumber = numberIn(planned.topSeat.leagueId);
    if (topNumber != null) {
      await push(
        planned.substitute,
        RunH2hAbsence.promotedTitle(topNumber),
        'صعدت بدلاً من لاعب غائب، وتلعب في المجموعة $topNumber من الجولة '
        '$fromRound، $record',
      );
    }
  }
  return Result.ok(
    H2hAbsenceRun(warned: warned, moved: moved, unfilled: plan.unfilled.length),
  );
}

/// Each player's record in the month before [month], which orders the
/// substitutes.
Future<Result<Map<UserId, H2hCommitment>>> _commitmentBefore(
  DateTime month, {
  required H2hLeagueStore leagues,
  required H2hRoundStore rounds,
  required H2hSheetReader sheets,
  required H2hOutcomeReader? outcomes,
}) async {
  final previous = H2hLeaguePolicy.previousMonthOf(month);
  final roundsResult = await rounds.roundsOf(previous);
  if (roundsResult is Err<List<H2hRound>>) {
    return Result.err(roundsResult.error);
  }
  final previousRounds = (roundsResult as Ok<List<H2hRound>>).value;
  final bookResult = await H2hMonthBook.load(
    leagues: leagues,
    reader: sheets,
    monthStart: previous,
    rounds: previousRounds,
  );
  if (bookResult is Err<H2hMonthBook>) {
    return Result.err(bookResult.error);
  }
  final book = (bookResult as Ok<H2hMonthBook>).value;
  var right = const <UserId, int>{};
  if (outcomes != null) {
    final read = await outcomes.outcomesOf(previous);
    if (read is Err<Map<UserId, int>>) {
      return Result.err(read.error);
    }
    right = (read as Ok<Map<UserId, int>>).value;
  }

  final absent = <UserId, int>{};
  final predicted = <UserId, int>{};
  final exact = <UserId, int>{};
  final points = <UserId, int>{};
  for (final group in book.groups) {
    final sheet = book.sheets[group.leagueId];
    if (sheet == null) {
      continue;
    }
    final scoreOf = <(UserId, int), H2hRoundScore>{
      for (final s in sheet.scores) (s.userId, s.round): s,
    };
    for (final member in sheet.members) {
      final user = member.userId;
      for (final round in previousRounds) {
        if (!sheet.settledRounds.contains(round.number) ||
            !member.activeIn(round.number)) {
          continue;
        }
        final score = scoreOf[(user, round.number)];
        absent[user] =
            (absent[user] ?? 0) + (score == null || !score.present ? 1 : 0);
        if (score != null) {
          predicted[user] = (predicted[user] ?? 0) + score.predictedCount;
          exact[user] = (exact[user] ?? 0) + score.exactCount;
          points[user] = (points[user] ?? 0) + score.points;
        }
      }
    }
  }
  return Result.ok(<UserId, H2hCommitment>{
    for (final user in absent.keys)
      user: H2hCommitment(
        absentRounds: absent[user] ?? 0,
        predicted: predicted[user] ?? 0,
        exact: exact[user] ?? 0,
        outcomes: right[user] ?? 0,
        points: points[user] ?? 0,
      ),
  });
}
