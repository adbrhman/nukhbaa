import 'package:application/src/common/clock.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKsqd10c
/// Use-case: change the system a group competes in (sqd10,
/// docs/handoff/group-system-change-plan.md).
///
/// **Owner-only**: as with `RenameGroup`, the gate is the per-group
/// [GroupRole], enforced here. A non-owner member is refused
/// `group.not_owner`, a non-member `group.not_a_member` (no existence oracle).
///
/// **The rules** live in `Group.changeSystem`: the current system again changes
/// nothing, a duels group cannot leave it (`group.system_locked`), and moving
/// to duels needs six members (`group.duels_needs_six`) and records the moment
/// of the change as `duelsSince`. An unknown system token is refused
/// `group.system_unknown`.
///
/// Never throws; returns the saved [Group] as a typed [Result].
final class ChangeGroupSystem {
  /// Creates the use-case over its collaborators.
  const ChangeGroupSystem({
    required GroupRepository repository,
    required Clock clock,
  }) : _repository = repository,
       _clock = clock;

  final GroupRepository _repository;
  final Clock _clock;

  /// Moves group [groupId] to the system named by [system] (its wire token) on
  /// behalf of [principal] (must be owner).
  Future<Result<Group>> call({
    required AuthenticatedUser principal,
    required String groupId,
    required String system,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final groupIdResult = GroupId.tryParse(groupId);
    if (groupIdResult is Err<GroupId>) {
      return Result.err(groupIdResult.error);
    }
    final gId = (groupIdResult as Ok<GroupId>).value;

    final systemResult = GroupSystem.tryParse(system);
    if (systemResult is Err<GroupSystem>) {
      return Result.err(systemResult.error);
    }
    final target = (systemResult as Ok<GroupSystem>).value;

    final gate = await _requireOwner(gId, principal.userId);
    if (gate is Err<Group>) {
      return Result.err(gate.error);
    }
    final group = (gate as Ok<Group>).value;

    final listed = await _repository.listMemberships(gId);
    if (listed is Err<List<GroupMembership>>) {
      return Result.err(listed.error);
    }
    final memberCount = (listed as Ok<List<GroupMembership>>).value.length;

    final changed = group.changeSystem(
      target,
      memberCount: memberCount,
      now: _clock.nowUtc(),
    );
    if (changed is Err<Group>) {
      return Result.err(changed.error);
    }
    final updated = (changed as Ok<Group>).value;

    final saved = await _repository.updateGroup(updated);
    return switch (saved) {
      Ok<void>() => Result.ok(updated),
      Err<void>(:final error) => Result.err(error),
    };
  }

  /// Resolves the group and asserts [userId] is its owner. A missing
  /// membership (or an absent group) is `group.not_a_member`; a member who is
  /// not the owner is `group.not_owner`.
  Future<Result<Group>> _requireOwner(GroupId groupId, UserId userId) async {
    final membershipResult = await _repository.findMembership(groupId, userId);
    if (membershipResult is Err<GroupMembership?>) {
      return Result.err(membershipResult.error);
    }
    final membership = (membershipResult as Ok<GroupMembership?>).value;
    if (membership == null) {
      return const Result.err(
        AppError.authorization(
          'group.not_a_member',
          'Only a member of the group may perform this action',
        ),
      );
    }
    if (!membership.isOwner) {
      return const Result.err(
        AppError.authorization(
          'group.not_owner',
          'Only the group owner may perform this action',
        ),
      );
    }

    final groupResult = await _repository.findGroup(groupId);
    if (groupResult is Err<Group?>) {
      return Result.err(groupResult.error);
    }
    final group = (groupResult as Ok<Group?>).value;
    if (group == null) {
      return const Result.err(
        AppError.authorization(
          'group.not_a_member',
          'Only a member of the group may perform this action',
        ),
      );
    }
    return Result.ok(group);
  }
}
