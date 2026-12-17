import 'dart:math';

import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/advance_friend_duel_knockout.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_team_store.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// What the owner decides about a full friend duel room.
enum FriendDuelReviewDecision {
  /// The room runs: its seats and round order are drawn and it starts.
  approve,

  /// The room is turned down; it never runs.
  reject,
}

/// Use-case: the owner of the app reviews a full friend duel room and either
/// approves or rejects it (docs/handoff/friends-duels-plan.md, fdl08).
///
/// Only an owner seat ([OwnerNotices.isOwner]): a player is refused by the
/// role gate, any other admin with `admin.owner_only`, and a seat lookup that
/// fails refuses too (it fails closed). The approver is the principal.
///
/// The room must be [FriendDuelStatus.awaitingApproval], not suspended and
/// not deleted: a missing room is `friend_duel.not_found`, a deleted one
/// `friend_duel.deleted`, a suspended one `friend_duel.suspended` (the owner
/// resumes it first), and any other status `friend_duel.not_awaiting_approval`.
///
/// Approving goes in the order of the plan. First the room must be full: the
/// players are read and drawn only when they are exactly the room's size
/// (`friend_duel.not_full`). Then the draw: the seats (`drawSeats` of
/// [FriendDuelPolicy]) and the secret order of the rounds (`drawTurns`),
/// checked once by scheduling them. Then the room moves to running, in the
/// store's one transaction, which also writes the seats, the round order,
/// the approver and the time. Nothing is written before that, so a refusal
/// leaves the room as it was.
///
/// The draw is made from the players read a moment earlier, so the store
/// compares them with the room's players under its lock: a room that lost a
/// player and filled again with another in between is refused with
/// `friend_duel.players_changed`, and the owner approves again. The seats and
/// the round order never come back in the result, which is the room alone.
///
/// A team room's first stage of ties is drawn right after the approval
/// (`AdvanceFriendDuelKnockout`); if that fails the approval still stands and
/// the scheduler draws it later.
///
/// A team room is drawn between its teams (`FriendDuelTeamPolicy`): every
/// team must be at the room's team size with its leader in it
/// (`friend_duel.not_full`), and the team store writes the draw. Without that
/// store it is refused (`friend_duel.teams_unavailable`). Rejecting is the
/// same for both kinds of room.
///
/// Rejecting only moves the room to rejected; the creator's unfinished room
/// is free again. No reason is kept: the creator hears it from the owner.
///
/// Never throws; returns a typed [Result].
final class ReviewFriendDuel {
  /// Creates the use-case over its collaborators. [random] is the source of
  /// the draw; the default is secure, a test hands in a seeded one.
  ReviewFriendDuel({
    required FriendDuelStore store,
    required OwnerNotices owners,
    required Clock clock,
    Random? random,
    FriendDuelTeamStore? teams,
    AdvanceFriendDuelKnockout? knockout,
  }) : _knockout = knockout,
       _teams = teams,
       _store = store,
       _owners = owners,
       _clock = clock,
       _random = random ?? Random.secure();

  final FriendDuelStore _store;
  final OwnerNotices _owners;
  final Clock _clock;
  final Random _random;
  final FriendDuelTeamStore? _teams;
  final AdvanceFriendDuelKnockout? _knockout;

  static const AppError _teamsUnavailable = AppError.invariant(
    'friend_duel.teams_unavailable',
    'Team rooms cannot be approved yet',
  );

  static const AppError _teamNotFull = AppError.invariant(
    'friend_duel.not_full',
    'Every team must be full before the draw',
  );

  static const AppError _ownerOnly = AppError.invariant(
    'admin.owner_only',
    'Reviewing a friend duel room is for the owner alone',
  );

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _deleted = AppError.invariant(
    'friend_duel.deleted',
    'The room was deleted',
  );

  static const AppError _suspended = AppError.invariant(
    'friend_duel.suspended',
    'The room is suspended',
  );

  static const AppError _notAwaitingApproval = AppError.invariant(
    'friend_duel.not_awaiting_approval',
    'The room is not waiting for the owner',
  );

  /// Applies [decision] to the room [duelId] for [principal]; returns the
  /// room as stored after it.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required FriendDuelReviewDecision decision,
  }) async {
    final role = Authorization.requireRole(principal, PlatformRole.admin);
    if (role is Err<AuthenticatedUser>) {
      return Result.err(role.error);
    }
    final seated = switch (await _owners.isOwner(principal.userId)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (!seated) {
      return const Result.err(_ownerOnly);
    }

    final idResult = FriendDuelId.tryParse(duelId);
    if (idResult is Err<FriendDuelId>) {
      return Result.err(idResult.error);
    }
    final id = (idResult as Ok<FriendDuelId>).value;

    final found = await _store.findById(id);
    if (found is Err<FriendDuel?>) {
      return Result.err(found.error);
    }
    final duel = (found as Ok<FriendDuel?>).value;
    if (duel == null) {
      return const Result.err(_notFound);
    }
    if (duel.isDeleted) {
      return const Result.err(_deleted);
    }
    if (duel.isSuspended) {
      return const Result.err(_suspended);
    }
    if (duel.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(_notAwaitingApproval);
    }

    final now = _clock.nowUtc();
    return switch (decision) {
      FriendDuelReviewDecision.reject => _store.reject(
        duelId: id,
        by: principal.userId,
        at: now,
      ),
      FriendDuelReviewDecision.approve => _approve(
        duel: duel,
        by: principal.userId,
        at: now,
      ),
    };
  }

  Future<Result<FriendDuel>> _approve({
    required FriendDuel duel,
    required UserId by,
    required DateTime at,
  }) async {
    // NKtmd06
    if (duel.mode == FriendDuelMode.teams) {
      return _approveTeams(duel: duel, by: by, at: at);
    }
    final playersResult = await _store.playersOf(duel.id);
    if (playersResult is Err<List<UserId>>) {
      return Result.err(playersResult.error);
    }
    final players = (playersResult as Ok<List<UserId>>).value;

    final seatsResult = FriendDuelPolicy.drawSeats(
      players: players,
      size: duel.size,
      random: _random,
    );
    if (seatsResult is Err<List<H2hDrawSeat>>) {
      return Result.err(seatsResult.error);
    }
    final seats = (seatsResult as Ok<List<H2hDrawSeat>>).value;
    final turns = FriendDuelPolicy.drawTurns(size: duel.size, random: _random);

    final schedule = FriendDuelPolicy.schedule(seats: seats, turns: turns);
    if (schedule is Err<List<FriendDuelPairing>>) {
      return Result.err(schedule.error);
    }

    return _store.approve(
      duelId: duel.id,
      by: by,
      at: at,
      seats: seats,
      turns: turns,
    );
  }

  Future<Result<FriendDuel>> _approveTeams({
    required FriendDuel duel,
    required UserId by,
    required DateTime at,
  }) async {
    final store = _teams;
    if (store == null) {
      return const Result.err(_teamsUnavailable);
    }
    final teamsResult = await store.teamsOf(duel.id);
    if (teamsResult is Err<List<FriendDuelTeam>>) {
      return Result.err(teamsResult.error);
    }
    final teams = (teamsResult as Ok<List<FriendDuelTeam>>).value;

    final rostersResult = await store.rostersOf(duel.id);
    if (rostersResult is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return Result.err(rostersResult.error);
    }
    final rosters =
        (rostersResult as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    for (final team in teams) {
      final roster = rosters[team.id] ?? const <UserId>[];
      if (roster.length != duel.teamSize || !roster.contains(team.leaderId)) {
        return const Result.err(_teamNotFull);
      }
    }

    final seatsResult = FriendDuelTeamPolicy.drawSeats(
      teams: [for (final team in teams) team.id],
      teamCount: duel.teamCount ?? 0,
      random: _random,
    );
    if (seatsResult is Err<List<FriendDuelTeamSeat>>) {
      return Result.err(seatsResult.error);
    }
    final seats = (seatsResult as Ok<List<FriendDuelTeamSeat>>).value;
    final turns = FriendDuelTeamPolicy.drawTurns(
      teamCount: seats.length,
      random: _random,
    );

    final schedule = FriendDuelTeamPolicy.schedule(seats: seats, turns: turns);
    if (schedule is Err<List<FriendDuelTeamPairing>>) {
      return Result.err(schedule.error);
    }

    final approved = await store.approveTeamRoom(
      duelId: duel.id,
      by: by,
      at: at,
      seats: seats,
      turns: turns,
    );
    // NKtlg13: the first stage is drawn at once. A failure is left to the
    // scheduler, which draws a running room without ties on its next look.
    final knockout = _knockout;
    if (knockout != null && approved is Ok<FriendDuel>) {
      await knockout(approved.value);
    }
    return approved;
  }
}
