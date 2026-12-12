import 'package:application/src/gamification/get_friend_duel.dart';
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

/// Moves on the rooms whose rounds are settled (fdl13b3b): `running` to
/// `final` once the round-robin is, then `final` to `finished` with its
/// champion once the final is. A server job: it takes no principal. One room's
/// failure never stops the others.
final class AdvanceFriendDuels {
  /// Creates the use-case over its collaborators.
  const AdvanceFriendDuels({
    required FriendDuelStore store,
    required FriendDuelSheetReader sheets,
  }) : _store = store,
       _sheets = sheets;

  final FriendDuelStore _store;
  final FriendDuelSheetReader _sheets;

  static const AppError _inconsistent = AppError.invariant(
    'friend_duel.sheet_inconsistent',
    'The seats of the room are not a complete draw',
  );

  /// Runs once over every room that may move on.
  Future<Result<FriendDuelAdvanceRun>> call() async {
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
