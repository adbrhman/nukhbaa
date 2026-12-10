import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: the owner of the app lists every friend duel room of every group
/// (docs/handoff/friends-duels-plan.md, fdl09).
///
/// Only an owner seat ([OwnerNotices.isOwner]): a player is refused by the
/// role gate, any other admin with `admin.owner_only`, and a seat lookup that
/// fails refuses too (it fails closed).
///
/// The list is the store's: newest room first, deleted and suspended rooms
/// included (the owner sees them and the flags say which they are), each with
/// the name of its group and the number of players seated. The names of the
/// players are not here; the route's mapper adds them (fdl16).
///
/// Never throws; returns a typed [Result].
final class ListAllFriendDuels {
  /// Creates the use-case over its collaborators.
  ListAllFriendDuels({
    required FriendDuelStore store,
    required OwnerNotices owners,
  }) : _store = store,
       _owners = owners;

  final FriendDuelStore _store;
  final OwnerNotices _owners;

  static const AppError _ownerOnly = AppError.invariant(
    'admin.owner_only',
    'Listing every friend duel room is for the owner alone',
  );

  /// Lists the rooms for [principal].
  Future<Result<List<FriendDuelOverview>>> call({
    required AuthenticatedUser principal,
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
    return _store.listAll();
  }
}
