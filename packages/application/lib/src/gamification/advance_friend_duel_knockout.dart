import 'dart:math';

import 'package:application/src/common/clock.dart';
import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/friend_duel_stage_plan.dart';
import 'package:application/src/gamification/ports/friend_duel_month_reader.dart';
import 'package:application/src/gamification/ports/friend_duel_sheet_reader.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_team_store.dart';
import 'package:application/src/gamification/ports/friend_duel_tie_store.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// What one call of [AdvanceFriendDuelKnockout] did to one room.
final class FriendDuelKnockoutStep {
  /// Creates the report.
  const FriendDuelKnockoutStep({
    this.stagesDrawn = 0,
    this.legsSettled = 0,
    this.extraTimesAdded = 0,
    this.tiesDecided = 0,
    this.champion,
    this.startedFinal = false,
  });

  /// Stages drawn and stored.
  final int stagesDrawn;

  /// Legs whose points were written.
  final int legsSettled;

  /// Extra times added to ties that were level after their two legs.
  final int extraTimesAdded;

  /// Ties given their winner.
  final int tiesDecided;

  /// The team crowned by this call; null when the knockout is not over.
  final FriendDuelTeamId? champion;

  /// Whether this call moved the room to its final.
  final bool startedFinal;
}

/// What one pass over a room changed; the loop runs until a pass changes
/// nothing.
typedef _Pass = ({bool changed, bool over});

/// The room being moved on, with what was read once at the start of the call.
final class _Room {
  _Room({
    required this.duel,
    required this.teams,
    required this.rosters,
    required this.seats,
    required this.totals,
    required this.openRound,
  }) : status = duel.status;

  final FriendDuel duel;
  final List<FriendDuelTeam> teams;
  final Map<UserId, FriendDuelTeamId> rosters;
  final Map<FriendDuelTeamId, int> seats;
  final Map<(FriendDuelTeamId, int), FriendDuelTeamRoundScore> totals;

  /// The first round that is not locked: where the next legs are played.
  final int openRound;

  FriendDuelStatus status;
  int stagesDrawn = 0;
  int legsSettled = 0;
  int extraTimesAdded = 0;
  int tiesDecided = 0;
  bool startedFinal = false;
  FriendDuelTeamId? champion;

  FriendDuelKnockoutStep get step => FriendDuelKnockoutStep(
    stagesDrawn: stagesDrawn,
    legsSettled: legsSettled,
    extraTimesAdded: extraTimesAdded,
    tiesDecided: tiesDecided,
    champion: champion,
    startedFinal: startedFinal,
  );
}

/// Moves one team room on through its two-leg knockout (owner's decisions of
/// 2026-12-14, docs/handoff/two-leg-duels-plan.md sections 1 and 3):
///
/// * a running room with no ties gets the draw of its first stage;
/// * a leg whose round is settled gets the points of its two teams, the sum
///   of their players' points in that round (`FriendDuelTeamScoring`);
/// * a tie with two settled legs is decided by their total, goes to an extra
///   time (a third leg, in the first round that is not locked) when level,
///   and is tie-broken when still level after it (`FriendDuelTiePolicy`);
/// * when every tie of a stage is decided the winners are drawn into the next
///   stage, from the first round that is not locked; the last stage is the
///   final, and its winner is the champion.
///
/// The room moves to its final as soon as the last stage is drawn, because
/// the store finishes only a room in its final.
///
/// One call does every step the settled rounds allow and then stops; the
/// next call carries on from what the store holds, so a call that failed
/// half way is simply run again. It takes the room already read and has no
/// switch of its own: whoever calls it (tlg04c wires it into
/// `AdvanceFriendDuels`) owns the owners' `friend_duels` switch.
///
/// Never throws; returns a typed [Result].
// NKtlg04b
final class AdvanceFriendDuelKnockout {
  /// Creates the use-case over its collaborators. [random] is the source of
  /// the draws; the default is secure, a test hands in a seeded one.
  AdvanceFriendDuelKnockout({
    required FriendDuelStore store,
    required FriendDuelSheetReader sheets,
    required FriendDuelTeamStore teams,
    required FriendDuelTieStore ties,
    required FriendDuelMonthReader months,
    required Clock clock,
    required IdGenerator ids,
    Random? random,
  }) : _store = store,
       _sheets = sheets,
       _teams = teams,
       _ties = ties,
       _months = months,
       _clock = clock,
       _ids = ids,
       _random = random ?? Random.secure();

  final FriendDuelStore _store;
  final FriendDuelSheetReader _sheets;
  final FriendDuelTeamStore _teams;
  final FriendDuelTieStore _ties;
  final FriendDuelMonthReader _months;
  final Clock _clock;
  final IdGenerator _ids;
  final Random _random;

  /// More passes than any room needs in one call: a stage takes a handful
  /// (settle, decide, draw), and a room has at most three stages.
  static const int _maxPasses = 40;

  static const AppError _notTeamRoom = AppError.invariant(
    'friend_duel.not_team_room',
    'Only a team room has a knockout',
  );

  static const AppError _notPlaying = AppError.invariant(
    'friend_duel.not_running',
    'The knockout is played while the room is running or in its final',
  );

  static const AppError _suspended = AppError.invariant(
    'friend_duel.suspended',
    'The room is suspended or deleted',
  );

  static const AppError _inconsistent = AppError.invariant(
    'friend_duel.sheet_inconsistent',
    'The seats of the room are not a complete draw',
  );

  static const AppError _brokenTie = AppError.invariant(
    'friend_duel.invalid_tie',
    'The record of the tie is not consistent.',
  );

  static const AppError _runaway = AppError.invariant(
    'friend_duel.knockout_runaway',
    'The knockout did not settle in a bounded number of steps',
  );

  /// Does every step the settled rounds of [duel] allow.
  Future<Result<FriendDuelKnockoutStep>> call(FriendDuel duel) async {
    if (duel.mode != FriendDuelMode.teams) {
      return const Result.err(_notTeamRoom);
    }
    if (duel.status != FriendDuelStatus.running &&
        duel.status != FriendDuelStatus.finalMatch) {
      return const Result.err(_notPlaying);
    }
    if (duel.isSuspended || duel.isDeleted) {
      return const Result.err(_suspended);
    }

    final listed = await _teams.teamsOf(duel.id);
    if (listed is Err<List<FriendDuelTeam>>) {
      return Result.err(listed.error);
    }
    final teams = (listed as Ok<List<FriendDuelTeam>>).value;
    final rostered = await _teams.rostersOf(duel.id);
    if (rostered is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return Result.err(rostered.error);
    }
    final players = (rostered as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    final rosters = <UserId, FriendDuelTeamId>{
      for (final MapEntry(:key, :value) in players.entries)
        for (final player in value) player: key,
    };
    final seats = <FriendDuelTeamId, int>{
      for (final team in teams)
        if (team.slot case final int slot) team.id: slot,
    };
    final count = duel.teamCount ?? 0;
    if (count < FriendDuelTeamPolicy.minTeams ||
        teams.length != count ||
        rosters.length != duel.size ||
        seats.length != count ||
        seats.values.toSet().length != count) {
      return const Result.err(_inconsistent);
    }

    final read = await _sheets.sheetOf(duel);
    if (read is Err<FriendDuelSheet>) {
      return Result.err(read.error);
    }
    final sheet = (read as Ok<FriendDuelSheet>).value;
    var lastLocked = 0;
    for (final round in sheet.lockedRounds) {
      if (round > lastLocked) {
        lastLocked = round;
      }
    }
    final room = _Room(
      duel: duel,
      teams: teams,
      rosters: rosters,
      seats: seats,
      totals: {
        for (final score in FriendDuelTeamScoring.roundScores(
          rosters: rosters,
          scores: sheet.scores,
        ))
          (score.teamId, score.round): score,
      },
      openRound: lastLocked + 1,
    );
    return _run(room, sheet.settledRounds);
  }

  Future<Result<FriendDuelKnockoutStep>> _run(
    _Room room,
    Set<int> settledRounds,
  ) async {
    for (var pass = 0; pass < _maxPasses; pass++) {
      final moved = await _pass(room, settledRounds);
      if (moved is Err<_Pass>) {
        return Result.err(moved.error);
      }
      final (:changed, :over) = (moved as Ok<_Pass>).value;
      if (over || !changed) {
        return Result.ok(room.step);
      }
    }
    return const Result.err(_runaway);
  }

  /// One look at the room as the store holds it, and the first kind of step
  /// it allows: the first draw, the final, the legs, the ties, the stage.
  Future<Result<_Pass>> _pass(_Room room, Set<int> settledRounds) async {
    const idle = (changed: false, over: false);
    const moved = (changed: true, over: false);

    final read = await _ties.tiesOf(room.duel.id);
    if (read is Err<List<FriendDuelTie>>) {
      return Result.err(read.error);
    }
    final ties = (read as Ok<List<FriendDuelTie>>).value;
    final stageCount = FriendDuelTiePolicy.stageCount(room.teams.length);

    if (ties.isEmpty) {
      final drawn = await _drawStage(
        room,
        stage: 1,
        teams: [for (final team in room.teams) team.id],
      );
      return drawn is Err<void>
          ? Result.err(drawn.error)
          : const Result.ok(moved);
    }

    var stage = 0;
    for (final tie in ties) {
      if (tie.stage > stage) {
        stage = tie.stage;
      }
    }
    if (stage > stageCount) {
      return const Result.err(_brokenTie);
    }

    if (stage == stageCount && room.status == FriendDuelStatus.running) {
      final started = await _store.startFinal(duelId: room.duel.id);
      if (started is Err<FriendDuel>) {
        return Result.err(started.error);
      }
      room.status = FriendDuelStatus.finalMatch;
      room.startedFinal = true;
      return const Result.ok(moved);
    }

    final open = [
      for (final tie in ties)
        if (tie.stage == stage && tie.winnerTeamId == null) tie,
    ];

    var changed = false;
    for (final tie in open) {
      final second = tie.secondTeamId;
      if (second == null) {
        return const Result.err(_brokenTie);
      }
      for (final leg in tie.legs) {
        if (leg.isSettled || !settledRounds.contains(leg.roundNo)) {
          continue;
        }
        final settled = await _ties.settleLeg(
          tieId: tie.id,
          legNo: leg.legNo,
          firstPoints: room.totals[(tie.firstTeamId, leg.roundNo)]?.points ?? 0,
          secondPoints: room.totals[(second, leg.roundNo)]?.points ?? 0,
          at: _clock.nowUtc(),
        );
        if (settled is Err<void>) {
          return Result.err(settled.error);
        }
        room.legsSettled++;
        changed = true;
      }
    }
    if (changed) {
      return const Result.ok(moved);
    }

    for (final tie in open) {
      final decided = await _decide(room, tie);
      if (decided is Err<bool>) {
        return Result.err(decided.error);
      }
      if ((decided as Ok<bool>).value) {
        changed = true;
      }
    }
    if (changed) {
      return const Result.ok(moved);
    }

    final winners = friendDuelStageWinners(ties, stage);
    if (winners == null) {
      return const Result.ok(idle);
    }
    if ((winners.length == 1) != (stage == stageCount)) {
      return const Result.err(_brokenTie);
    }
    if (winners.length == 1) {
      final closed = await _teams.finishTeamRoom(
        duelId: room.duel.id,
        champion: winners.single,
      );
      if (closed is Err<FriendDuel>) {
        return Result.err(closed.error);
      }
      room.champion = winners.single;
      return const Result.ok((changed: true, over: true));
    }
    final drawn = await _drawStage(room, stage: stage + 1, teams: winners);
    return drawn is Err<void>
        ? Result.err(drawn.error)
        : const Result.ok(moved);
  }

  Future<Result<void>> _drawStage(
    _Room room, {
    required int stage,
    required List<FriendDuelTeamId> teams,
  }) async {
    final planned = planFriendDuelStage(
      stage: stage,
      teams: teams,
      firstRound: room.openRound,
      random: _random,
      ids: _ids,
    );
    if (planned is Err<List<FriendDuelTie>>) {
      return Result.err(planned.error);
    }
    final stored = await _ties.addStage(
      duelId: room.duel.id,
      ties: (planned as Ok<List<FriendDuelTie>>).value,
      at: _clock.nowUtc(),
    );
    if (stored is Err<void>) {
      return Result.err(stored.error);
    }
    room.stagesDrawn++;
    return const Result.ok(null);
  }

  /// Decides [tie] or adds its extra time, when its settled legs allow it.
  /// Returns whether it wrote anything.
  Future<Result<bool>> _decide(_Room room, FriendDuelTie tie) async {
    final second = tie.secondTeamId;
    final settled = [
      for (final leg in tie.legs)
        if (leg.isSettled) leg,
    ]..sort((a, b) => a.legNo.compareTo(b.legNo));
    if (second == null || tie.legs.length < 2) {
      return const Result.err(_brokenTie);
    }
    if (settled.length < 2) {
      return const Result.ok(false);
    }

    var firstMonthly = 0;
    var secondMonthly = 0;
    if (settled.length == 3) {
      final firstPlayers = _playersOf(room, tie.firstTeamId);
      final secondPlayers = _playersOf(room, second);
      final read = await _months.monthlyPointsOf(
        duel: room.duel,
        players: [...firstPlayers, ...secondPlayers],
        roundNo: settled.last.roundNo,
      );
      if (read is Err<Map<UserId, int>>) {
        return Result.err(read.error);
      }
      final points = (read as Ok<Map<UserId, int>>).value;
      for (final player in firstPlayers) {
        firstMonthly += points[player] ?? 0;
      }
      for (final player in secondPlayers) {
        secondMonthly += points[player] ?? 0;
      }
    }

    final outcome = FriendDuelTiePolicy.decide(
      first: _side(room, tie.firstTeamId, settled, true, firstMonthly),
      second: _side(room, second, settled, false, secondMonthly),
    );
    if (outcome is Err<FriendDuelTieOutcome>) {
      return Result.err(outcome.error);
    }
    final value = (outcome as Ok<FriendDuelTieOutcome>).value;
    if (value is FriendDuelTieDecided) {
      final decided = await _ties.decideTie(
        tieId: tie.id,
        winner: value.winner,
        decidedBy: value.decidedBy,
        at: _clock.nowUtc(),
      );
      if (decided is Err<void>) {
        return Result.err(decided.error);
      }
      room.tiesDecided++;
      return const Result.ok(true);
    }
    // Level after two legs: one extra time, once.
    if (tie.legs.length > 2) {
      return const Result.ok(false);
    }
    final added = await _ties.addExtraTime(
      tieId: tie.id,
      roundNo: room.openRound,
    );
    if (added is Err<void>) {
      return Result.err(added.error);
    }
    room.extraTimesAdded++;
    return const Result.ok(true);
  }

  List<UserId> _playersOf(_Room room, FriendDuelTeamId team) => [
    for (final MapEntry(:key, :value) in room.rosters.entries)
      if (value == team) key,
  ];

  FriendDuelTieSide _side(
    _Room room,
    FriendDuelTeamId team,
    List<FriendDuelTieLeg> settled,
    bool isFirst,
    int monthlyPoints,
  ) {
    var exact = 0;
    for (final leg in settled) {
      exact += room.totals[(team, leg.roundNo)]?.exactCount ?? 0;
    }
    return FriendDuelTieSide(
      teamId: team,
      legPoints: [
        for (final leg in settled)
          (isFirst ? leg.firstPoints : leg.secondPoints)!,
      ],
      exactCount: exact,
      monthlyPoints: monthlyPoints,
      seat: room.seats[team]!,
    );
  }
}
