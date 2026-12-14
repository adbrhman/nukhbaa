import 'package:application/src/admin/ports/owner_switches.dart';
import 'package:application/src/gamification/advance_friend_duel_knockout.dart';
import 'package:application/src/gamification/get_friend_duel.dart';
import 'package:application/src/gamification/ports/friend_duel_sheet_reader.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_team_store.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Where one room got to in a run.
typedef _Step = ({bool startedFinal, bool finished, AppError? failure});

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
///
/// While the owners' `friend_duels` switch is off (fdl15b) no room moves and
/// none is crowned: a champion is written once and never changed. A switch
/// that cannot be read holds the run too, and is returned as its failure.
// NKfdl15b
final class AdvanceFriendDuels {
  /// Creates the use-case over its collaborators.
  const AdvanceFriendDuels({
    required FriendDuelStore store,
    required FriendDuelSheetReader sheets,
    required OwnerSwitches switches,
    FriendDuelTeamStore? teams,
    AdvanceFriendDuelKnockout? knockout,
  }) : _knockout = knockout,
       _store = store,
       _sheets = sheets,
       _switches = switches,
       _teamStore = teams;

  final FriendDuelStore _store;
  final FriendDuelSheetReader _sheets;
  final OwnerSwitches _switches;
  final FriendDuelTeamStore? _teamStore;
  final AdvanceFriendDuelKnockout? _knockout;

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

    // NKtlg04ca: a team room is moved by the two-leg knockout when the job
    // has one (tlg05 wires it on the server).
    final knockout = _knockout;
    if (knockout != null && duel.mode == FriendDuelMode.teams) {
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
    if (duel.mode == FriendDuelMode.teams) {
      return _advanceTeams(duel, sheet);
    }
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

  // NKtmd08
  /// A team room (section 16 of the plan): the table is the teams', over the
  /// rounds `1 .. teams - 1`, and the final is the round numbered `teams`.
  Future<_Step> _advanceTeams(FriendDuel duel, FriendDuelSheet sheet) async {
    var startedFinal = false;
    _Step stop([AppError? failure]) =>
        (startedFinal: startedFinal, finished: false, failure: failure);

    final store = _teamStore;
    if (store == null) {
      return stop(_teamsUnavailable);
    }
    final listed = await store.teamsOf(duel.id);
    if (listed is Err<List<FriendDuelTeam>>) {
      return stop(listed.error);
    }
    final teams = (listed as Ok<List<FriendDuelTeam>>).value;
    final rostered = await store.rostersOf(duel.id);
    if (rostered is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return stop(rostered.error);
    }
    final players = (rostered as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    final rosters = <UserId, FriendDuelTeamId>{
      for (final MapEntry(:key, :value) in players.entries)
        for (final player in value) player: key,
    };
    final count = duel.teamCount ?? 0;
    if (teams.length != count || rosters.length != duel.size) {
      return stop(_inconsistent);
    }

    // An odd number of teams has no round-robin: only the knockout plays it.
    if (count.isOdd) {
      return stop(_teamsUnavailable);
    }

    // NKtmd09d3
    final ranked = friendDuelTeamTable(
      sheet: sheet,
      teams: teams,
      playerTeams: rosters,
    );
    if (ranked is Err<FriendDuelTeamTable>) {
      return stop(ranked.error);
    }
    final (:placings, :complete) = (ranked as Ok<FriendDuelTeamTable>).value;
    if (!complete) {
      return stop();
    }
    if (duel.status == FriendDuelStatus.running) {
      final moved = await _store.startFinal(duelId: duel.id);
      if (moved is Err<FriendDuel>) {
        return stop(moved.error);
      }
      startedFinal = true;
    }
    if (!sheet.lockedRounds.contains(count) ||
        !sheet.settledRounds.contains(count)) {
      return stop();
    }
    final decided = await decideFriendDuelTeamFinal(
      sheets: _sheets,
      duel: duel,
      first: placings[0],
      second: placings[1],
      playerTeams: rosters,
    );
    if (decided is Err<FriendDuelTeamFinalDecision>) {
      return stop(decided.error);
    }
    final closed = await store.finishTeamRoom(
      duelId: duel.id,
      champion: (decided as Ok<FriendDuelTeamFinalDecision>).value.winner,
    );
    if (closed is Err<FriendDuel>) {
      return stop(closed.error);
    }
    return (startedFinal: startedFinal, finished: true, failure: null);
  }
}
