import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: a member of a group lists the friend duel rooms of that group
/// (docs/handoff/friends-duels-plan.md, fdl11).
///
/// Only a member of the group reads its list: anybody else is refused with
/// `group.not_a_member` before any room is read, as the group's month board
/// does. A player who left the group keeps his seat and reads his room by its
/// id (`GetFriendDuel`), but no longer sees the group's list.
///
/// Rooms that are shown: gathering, waiting for the owner, running, in the
/// final, and finished, newest first (the store's order). A suspended room is
/// shown and says so ([FriendDuel.isSuspended]). Hidden: deleted, cancelled
/// and rejected rooms. Each room carries the number of players seated and
/// whether the caller holds a seat in it. The names of the players and of the
/// creator are not here; the route's mapper adds them (fdl16).
///
/// Never throws; returns a typed [Result].
final class ListFriendDuels {
  /// Creates the use-case over its collaborators.
  const ListFriendDuels({
    required GroupRepository groups,
    required FriendDuelStore store,
  }) : _groups = groups,
       _store = store;

  final GroupRepository _groups;
  final FriendDuelStore _store;

  static const AppError _notMember = AppError.authorization(
    'group.not_a_member',
    'Only a member of the group may list its friend duel rooms',
  );

  /// Lists the rooms of the group [groupId] for [principal].
  Future<Result<List<FriendDuelListing>>> call({
    required AuthenticatedUser principal,
    required String groupId,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final groupResult = GroupId.tryParse(groupId);
    if (groupResult is Err<GroupId>) {
      return Result.err(groupResult.error);
    }
    final group = (groupResult as Ok<GroupId>).value;

    final membership = await _groups.findMembership(group, principal.userId);
    if (membership is Err<GroupMembership?>) {
      return Result.err(membership.error);
    }
    if ((membership as Ok<GroupMembership?>).value == null) {
      return const Result.err(_notMember);
    }

    final listed = await _store.listByGroup(
      groupId: group,
      viewer: principal.userId,
    );
    if (listed is Err<List<FriendDuelListing>>) {
      return Result.err(listed.error);
    }
    return Result.ok(<FriendDuelListing>[
      for (final entry in (listed as Ok<List<FriendDuelListing>>).value)
        if (_isShown(entry.duel)) entry,
    ]);
  }

  static bool _isShown(FriendDuel duel) {
    if (duel.isDeleted) {
      return false;
    }
    return switch (duel.status) {
      FriendDuelStatus.gathering ||
      FriendDuelStatus.awaitingApproval ||
      FriendDuelStatus.running ||
      FriendDuelStatus.finalMatch ||
      FriendDuelStatus.finished => true,
      FriendDuelStatus.cancelled || FriendDuelStatus.rejected => false,
    };
  }
}
