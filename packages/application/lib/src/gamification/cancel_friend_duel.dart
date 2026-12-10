import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: the creator of a friend duel room cancels it before the owner of
/// the app approves it (docs/handoff/friends-duels-plan.md, fdl08).
///
/// A room can be cancelled while it is [FriendDuelStatus.gathering] or full
/// and waiting for the owner ([FriendDuelStatus.awaitingApproval]). Once the
/// owner approved it the creator can only write to the owner through support
/// (the plan); a room the owner suspended does not change either, until the
/// owner resumes it.
///
/// Only the creator cancels. The caller is the principal, never a request
/// field. Whether they are still in the group is not asked of the creator: a
/// creator who left the group keeps the room, and may still cancel it. Any
/// other caller learns only what they could already see: a member of the
/// group is refused with `friend_duel.not_creator`, while a room that is
/// missing, deleted, or of a group the caller is not in is
/// `friend_duel.not_found` for all three. A suspended room is
/// `friend_duel.suspended`; one that already began or ended is
/// `friend_duel.not_cancellable`.
///
/// The store re-checks the status under the room's lock, so a cancellation
/// that races the owner's approval loses cleanly. A cancelled room no longer
/// counts as its creator's unfinished room, so they may open another.
///
/// Never throws; returns a typed [Result].
final class CancelFriendDuel {
  /// Creates the use-case over its collaborators.
  const CancelFriendDuel({
    required GroupRepository groups,
    required FriendDuelStore store,
    required Clock clock,
  }) : _groups = groups,
       _store = store,
       _clock = clock;

  final GroupRepository _groups;
  final FriendDuelStore _store;
  final Clock _clock;

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _notCreator = AppError.authorization(
    'friend_duel.not_creator',
    'Only the creator of the room can cancel it',
  );

  static const AppError _suspended = AppError.invariant(
    'friend_duel.suspended',
    'The room is suspended',
  );

  static const AppError _notCancellable = AppError.invariant(
    'friend_duel.not_cancellable',
    'The room can no longer be cancelled',
  );

  /// Cancels the room [duelId] for [principal]; returns the room as stored
  /// after the cancellation.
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

    if (duel.creatorId != principal.userId) {
      final membership = await _groups.findMembership(
        duel.groupId,
        principal.userId,
      );
      if (membership is Err<GroupMembership?>) {
        return Result.err(membership.error);
      }
      if ((membership as Ok<GroupMembership?>).value == null) {
        return const Result.err(_notFound);
      }
      return const Result.err(_notCreator);
    }

    if (duel.isSuspended) {
      return const Result.err(_suspended);
    }
    if (duel.status != FriendDuelStatus.gathering &&
        duel.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(_notCancellable);
    }

    return _store.cancel(
      duelId: id,
      userId: principal.userId,
      at: _clock.nowUtc(),
    );
  }
}
