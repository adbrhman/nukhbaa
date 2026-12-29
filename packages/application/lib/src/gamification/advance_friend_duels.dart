import 'package:application/src/admin/ports/owner_switches.dart';
import 'package:application/src/gamification/advance_friend_duel_knockout.dart';
import 'package:application/src/gamification/get_friend_duel.dart';
import 'package:application/src/gamification/ports/friend_duel_day_store.dart';
import 'package:application/src/gamification/ports/friend_duel_sheet_reader.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// What one run of [AdvanceFriendDuels] did.
final class FriendDuelAdvanceRun {
  /// Creates the report.
  const FriendDuelAdvanceRun({
    this.finalsStarted = 0,
    this.finished = 0,
    this.failures = const <FriendDuelId, AppError>{},
  });

  /// Rooms moved to their final.
  final int finalsStarted;

  /// Rooms finished with a champion.
  final int finished;

  /// The rooms that could not be moved, each with its error.
  final Map<FriendDuelId, AppError> failures;
}

/// Moves on the rooms whose rounds are settled (fdl13b3b). An individual room
/// goes from `running` to `final` once the round-robin is, then to `finished`
/// with its champion once the final is. A team room is moved by the two-leg
/// knockout alone (NKtlg05e). A server job: it takes no principal. One room's
/// failure never stops the others.
///
/// While the owners' `friend_duels` switch is off (fdl15b) no room moves and
/// none is crowned: a champion is written once and never changed. A switch
/// that cannot be read holds the run too, and is returned as its failure.
///
/// The round days (0258) are kept first, switch on or off: a day's list is
/// frozen near its kickoff, not when the switch comes back.
// NKfdl15b
final class AdvanceFriendDuels {
  /// Creates the use-case over its collaborators.
  const AdvanceFriendDuels({
    required FriendDuelStore store,
    required FriendDuelSheetReader sheets,
    required OwnerSwitches switches,
    AdvanceFriendDuelKnockout? knockout,
    FriendDuelDayStore? days,
  }) : _days = days,
       _knockout = knockout,
       _store = store,
       _sheets = sheets,
       _switches = switches;

  final FriendDuelStore _store;
  final FriendDuelSheetReader _sheets;
  final OwnerSwitches _switches;
  final AdvanceFriendDuelKnockout? _knockout;
  final FriendDuelDayStore? _days;

  static const AppError _teamsUnavailable = AppError.invariant(
    'friend_duel.teams_unavailable',
    'Team rooms cannot be moved on here',
  );

  static const AppError _inconsistent = AppError.invariant(
    'friend_duel.sheet_inconsistent',
    'The seats of the room are not a complete draw',
  );

  /// Runs once over every room that may move on.
  Future<Result<FriendDuelAdvanceRun>> call() async {
    final days = _days;
    if (days != null) {
      final kept = await days.lockDue();
      if (kept is Err<int>) {
        return Result.err(kept.error);
      }
    }
    final on = await _switches.isOn(OwnerSwitch.friendDuels);
    if (on is Err<bool>) {
      return Result.err(on.error);
    }
    if (!(on as Ok<bool>).value) {
      return const Result.ok(FriendDuelAdvanceRun());
    }
    final listed = await _store.listToAdvance();
    if (listed is Err<List<FriendDuel>>) {
      return Result.err(listed.error);
    }
    var finalsStarted = 0;
    var finished = 0;
    final failures = <FriendDuelId, AppError>{};
    for (final duel in (listed as Ok<List<FriendDuel>>).value) {
      final step = await _advance(duel);
      if (step.startedFinal) {
        finalsStarted++;
      }
      if (step.finished) {
        finished++;
      }
      final failure = step.failure;
      if (failure != null) {
        failures[duel.id] = failure;
      }
    }
    return Result.ok(
      FriendDuelAdvanceRun(
        finalsStarted: finalsStarted,
        finished: finished,
        failures: Map<FriendDuelId, AppError>.unmodifiable(failures),
      ),
    );
  }

  Future<({bool startedFinal, bool finished, AppError? failure})> _advance(
    FriendDuel duel,
  ) async {
    var startedFinal = false;
    ({bool startedFinal, bool finished, AppError? failure}) stop([
      AppError? failure,
    ]) => (startedFinal: startedFinal, finished: false, failure: failure);

    // NKtlg04ca, NKtlg05e: a team room is moved by the two-leg knockout only.
    if (duel.mode == FriendDuelMode.teams) {
      final knockout = _knockout;
      if (knockout == null) {
        return stop(_teamsUnavailable);
      }
      final moved = await knockout(duel);
      if (moved is Err<FriendDuelKnockoutStep>) {
        return stop(moved.error);
      }
      final step = (moved as Ok<FriendDuelKnockoutStep>).value;
      return (
        startedFinal: step.startedFinal,
        finished: step.champion != null,
        failure: null,
      );
    }

    final read = await _sheets.sheetOf(duel);
    if (read is Err<FriendDuelSheet>) {
      return stop(read.error);
    }
    final sheet = (read as Ok<FriendDuelSheet>).value;
    if (!isCompleteFriendDuelDraw(sheet, duel.size)) {
      return stop(_inconsistent);
    }
    final table = friendDuelTable(sheet: sheet, size: duel.size);
    if (!table.complete || table.placings.length < 2) {
      return stop();
    }
    if (duel.status == FriendDuelStatus.running) {
      final moved = await _store.startFinal(duelId: duel.id);
      if (moved is Err<FriendDuel>) {
        return stop(moved.error);
      }
      startedFinal = true;
    }
    if (!sheet.lockedRounds.contains(duel.size) ||
        !sheet.settledRounds.contains(duel.size)) {
      return stop();
    }
    final decided = await decideFriendDuelFinal(
      sheets: _sheets,
      duel: duel,
      first: table.placings[0].standing.userId,
      second: table.placings[1].standing.userId,
    );
    if (decided is Err<FriendDuelFinalDecision>) {
      return stop(decided.error);
    }
    final closed = await _store.finish(
      duelId: duel.id,
      champion: (decided as Ok<FriendDuelFinalDecision>).value.winner,
    );
    if (closed is Err<FriendDuel>) {
      return stop(closed.error);
    }
    return (startedFinal: startedFinal, finished: true, failure: null);
  }
}
