import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: a player leaves a friend duel room before the owner has
/// reviewed it (docs/handoff/friends-duels-plan.md, fdl07).
///
/// Allowed while the room is [FriendDuelStatus.gathering] or full and
/// waiting for the owner ([FriendDuelStatus.awaitingApproval]); a full room
/// goes back to gathering, in the same transaction as the departure (the
/// store's). Once the owner has approved it the seat stays for good.
///
/// A team room is refused (`friend_duel.team_room`): a player leaves it
/// through their team (`RemoveFriendDuelTeamMember`), which keeps the leader
/// in it.
///
/// The player is the principal. Membership of the group is not asked: who
/// left the group keeps his seat, and may still give it up. The creator
/// cannot leave their own room (`friend_duel.creator_cannot_leave`): they
/// cancel it (fdl08). A room that is missing or deleted is
/// `friend_duel.not_found`; a suspended one does not change
/// (`friend_duel.suspended`); one the owner already approved is
/// `friend_duel.not_leavable`; a user who is not in it is refused by the
/// store (`friend_duel.not_member`).
///
/// Never throws; returns a typed [Result].
final class LeaveFriendDuel {
  /// Creates the use-case over its collaborators.
  const LeaveFriendDuel({required FriendDuelStore store, required Clock clock})
    : _store = store,
      _clock = clock;

  final FriendDuelStore _store;
  final Clock _clock;

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _suspended = AppError.invariant(
    'friend_duel.suspended',
    'The room is suspended',
  );

  static const AppError _teamRoom = AppError.invariant(
    'friend_duel.team_room',
    'A team room is joined and left through its teams',
  );

  static const AppError _creatorCannotLeave = AppError.invariant(
    'friend_duel.creator_cannot_leave',
    'The creator cannot leave the room; cancel it instead',
  );

  static const AppError _notLeavable = AppError.invariant(
    'friend_duel.not_leavable',
    'The room can no longer be left',
  );

  /// Takes [principal] out of the room [duelId]; returns the room as stored
  /// after the departure.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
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
    if (duel == null || duel.isDeleted) {
      return const Result.err(_notFound);
    }

    if (duel.isSuspended) {
      return const Result.err(_suspended);
    }
    // NKtmd06: in a team room a player leaves through the team.
    if (duel.mode == FriendDuelMode.teams) {
      return const Result.err(_teamRoom);
    }
    if (duel.creatorId == principal.userId) {
      return const Result.err(_creatorCannotLeave);
    }
    if (duel.status != FriendDuelStatus.gathering &&
        duel.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(_notLeavable);
    }

    return _store.removePlayer(
      duelId: id,
      userId: principal.userId,
      at: _clock.nowUtc(),
    );
  }
}
