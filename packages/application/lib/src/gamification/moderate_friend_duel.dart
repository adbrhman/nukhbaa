import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// What the owner does to a friend duel room besides reviewing it.
enum FriendDuelModeration {
  /// The unfinished room is suspended: it keeps its status and nothing in it
  /// moves until it is resumed.
  suspend,

  /// The suspended room is resumed.
  resume,

  /// The room is hidden; its rows stay, and nothing in it changes after.
  delete,
}

/// Use-case: the owner of the app suspends, resumes or deletes a friend duel
/// room (docs/handoff/friends-duels-plan.md, fdl09).
///
/// Only an owner seat ([OwnerNotices.isOwner]): a player is refused by the
/// role gate, any other admin with `admin.owner_only`, and a seat lookup that
/// fails refuses too (it fails closed). The acting owner is the principal.
///
/// The room's own rules decide what each action may do ([FriendDuel.suspend],
/// [FriendDuel.resume] and [FriendDuel.delete]), so the use-case asks the room
/// first and the store writes only what the room allowed: a missing room is
/// `friend_duel.not_found`, a deleted one `friend_duel.deleted` for all three
/// actions, an already suspended one `friend_duel.already_suspended`, a
/// finished, cancelled or rejected one `friend_duel.not_open` (it cannot be
/// suspended) and an unsuspended one `friend_duel.not_suspended` (it cannot be
/// resumed). A room is deleted in any state, suspended or not.
///
/// Reviewing a suspended room is refused (`friend_duel.suspended`), so the
/// owner resumes it here first.
///
/// Never throws; returns a typed [Result].
final class ModerateFriendDuel {
  /// Creates the use-case over its collaborators.
  ModerateFriendDuel({
    required FriendDuelStore store,
    required OwnerNotices owners,
    required Clock clock,
  }) : _store = store,
       _owners = owners,
       _clock = clock;

  final FriendDuelStore _store;
  final OwnerNotices _owners;
  final Clock _clock;

  static const AppError _ownerOnly = AppError.invariant(
    'admin.owner_only',
    'Moderating a friend duel room is for the owner alone',
  );

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  /// Applies [action] to the room [duelId] for [principal]; returns the room
  /// as stored after it.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required FriendDuelModeration action,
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

    final now = _clock.nowUtc();
    final allowed = switch (action) {
      FriendDuelModeration.suspend => duel.suspend(now),
      FriendDuelModeration.resume => duel.resume(),
      FriendDuelModeration.delete => duel.delete(now),
    };
    if (allowed is Err<FriendDuel>) {
      return Result.err(allowed.error);
    }

    return switch (action) {
      FriendDuelModeration.suspend => _store.suspend(
        duelId: id,
        by: principal.userId,
        at: now,
      ),
      FriendDuelModeration.resume => _store.resume(
        duelId: id,
        by: principal.userId,
        at: now,
      ),
      FriendDuelModeration.delete => _store.delete(
        duelId: id,
        by: principal.userId,
        at: now,
      ),
    };
  }
}
