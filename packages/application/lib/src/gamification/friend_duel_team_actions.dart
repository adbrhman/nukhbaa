import 'package:application/src/common/clock.dart';
import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/join_friend_duel.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_team_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKtmd05
const AppError _notFound = AppError.invariant(
  'friend_duel.not_found',
  'There is no such room',
);

const AppError _notGathering = AppError.invariant(
  'friend_duel.not_gathering',
  'The room is not gathering players',
);

const AppError _notLeader = AppError.authorization(
  'friend_duel.not_team_leader',
  'Only the leader of the team can do this',
);

const AppError _teamNotFound = AppError.invariant(
  'friend_duel.team_not_found',
  'There is no such team in the room',
);

/// The room [duelId] for a signed-in caller; a missing and a deleted room
/// are both `friend_duel.not_found`.
Future<Result<FriendDuel>> _roomOf(
  FriendDuelStore rooms,
  AuthenticatedUser principal,
  String duelId,
) async {
  final auth = Authorization.requireRole(principal, PlatformRole.user);
  if (auth is Err<AuthenticatedUser>) {
    return Result.err(auth.error);
  }
  final id = FriendDuelId.tryParse(duelId);
  if (id is Err<FriendDuelId>) {
    return Result.err(id.error);
  }
  final found = await rooms.findById((id as Ok<FriendDuelId>).value);
  if (found is Err<FriendDuel?>) {
    return Result.err(found.error);
  }
  final duel = (found as Ok<FriendDuel?>).value;
  if (duel == null || duel.isDeleted) {
    return const Result.err(_notFound);
  }
  return Result.ok(duel);
}

/// Whether [user] is a member of the group of [duel].
Future<Result<bool>> _inGroup(
  GroupRepository groups,
  FriendDuel duel,
  UserId user,
) async {
  final membership = await groups.findMembership(duel.groupId, user);
  return switch (membership) {
    Ok<GroupMembership?>(:final value) => Result.ok(value != null),
    Err<GroupMembership?>(:final error) => Result.err(error),
  };
}

/// Why the teams of [duel] cannot change at all, or null.
AppError? _closed(FriendDuel duel) {
  if (duel.isSuspended) {
    return const AppError.invariant(
      'friend_duel.suspended',
      'The room is suspended',
    );
  }
  if (duel.mode != FriendDuelMode.teams) {
    return const AppError.invariant(
      'friend_duel.not_team_room',
      'The room has no teams',
    );
  }
  return null;
}

/// The team [teamId] of the room [duelId].
Future<Result<FriendDuelTeam>> _teamOf(
  FriendDuelTeamStore teams,
  FriendDuelId duelId,
  FriendDuelTeamId teamId,
) async {
  final read = await teams.teamsOf(duelId);
  if (read is Err<List<FriendDuelTeam>>) {
    return Result.err(read.error);
  }
  for (final team in (read as Ok<List<FriendDuelTeam>>).value) {
    if (team.id == teamId) {
      return Result.ok(team);
    }
  }
  return const Result.err(_teamNotFound);
}

/// Use-case: a member of the group opens and names their own team in a
/// gathering team room, and leads it (docs/handoff/friends-duels-plan.md
/// section 16, tmd05).
///
/// The leader is the principal, and is seated in the team in the same write.
/// One team per leader; no more teams than the room holds; and the last one
/// is kept for the organizer of the room, who leads a team too
/// (`friend_duel.organizer_team_reserved`). A room the caller cannot see is
/// `friend_duel.not_found`; an individual room is
/// `friend_duel.not_team_room`.
///
/// Never throws; returns a typed [Result].
final class OpenFriendDuelTeam {
  /// Creates the use-case over its collaborators.
  const OpenFriendDuelTeam({
    required GroupRepository groups,
    required FriendDuelStore rooms,
    required FriendDuelTeamStore teams,
    required IdGenerator idGenerator,
    required Clock clock,
  }) : _groups = groups,
       _rooms = rooms,
       _teams = teams,
       _idGenerator = idGenerator,
       _clock = clock;

  final GroupRepository _groups;
  final FriendDuelStore _rooms;
  final FriendDuelTeamStore _teams;
  final IdGenerator _idGenerator;
  final Clock _clock;

  /// Opens the team [name] of [principal] in the room [duelId].
  Future<Result<FriendDuelTeam>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required String name,
  }) async {
    final found = await _roomOf(_rooms, principal, duelId);
    if (found is Err<FriendDuel>) {
      return Result.err(found.error);
    }
    final duel = (found as Ok<FriendDuel>).value;
    final member = await _inGroup(_groups, duel, principal.userId);
    if (member is Err<bool>) {
      return Result.err(member.error);
    }
    if (!(member as Ok<bool>).value) {
      return const Result.err(_notFound);
    }
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.status != FriendDuelStatus.gathering) {
      return const Result.err(_notGathering);
    }

    final id = FriendDuelTeamId.tryParse(_idGenerator.newUuid());
    if (id is Err<FriendDuelTeamId>) {
      return Result.err(id.error);
    }
    final created = FriendDuelTeam.create(
      id: (id as Ok<FriendDuelTeamId>).value,
      duelId: duel.id,
      leaderId: principal.userId,
      name: name,
      createdAt: _clock.nowUtc(),
    );
    if (created is Err<FriendDuelTeam>) {
      return Result.err(created.error);
    }
    final team = (created as Ok<FriendDuelTeam>).value;

    final read = await _teams.teamsOf(duel.id);
    if (read is Err<List<FriendDuelTeam>>) {
      return Result.err(read.error);
    }
    final teams = (read as Ok<List<FriendDuelTeam>>).value;
    if (teams.any((t) => t.leaderId == principal.userId)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.already_leads_team',
          'You already lead a team of the room',
        ),
      );
    }
    final wanted = duel.teamCount ?? 0;
    if (teams.length >= wanted) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.teams_full',
          'Every team of the room is opened',
        ),
      );
    }
    final organizerWaits =
        principal.userId != duel.creatorId &&
        !teams.any((t) => t.leaderId == duel.creatorId);
    if (organizerWaits && teams.length >= wanted - 1) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.organizer_team_reserved',
          "The last team is kept for the room's organizer",
        ),
      );
    }

    final saved = await _teams.openTeam(team);
    return switch (saved) {
      Ok<void>() => Result.ok(team),
      Err<void>(:final error) => Result.err(error),
    };
  }
}

/// Use-case: the leader of a team adds a member of the group to it, with no
/// acceptance asked (owner's decision, plan section 16, tmd05).
///
/// Only the leader, only while the room is gathering. The organizer of the
/// room leads their own team, so no other leader may add them
/// (`friend_duel.organizer_leads_own_team`). The seat that fills the room
/// moves it to the owner's review (the store's) and tells the owners; a
/// notice that fails never fails the addition.
///
/// Never throws; returns a typed [Result].
final class AddFriendDuelTeamMember {
  /// Creates the use-case over its collaborators.
  const AddFriendDuelTeamMember({
    required GroupRepository groups,
    required FriendDuelStore rooms,
    required FriendDuelTeamStore teams,
    required Clock clock,
    required OwnerNotices owners,
  }) : _groups = groups,
       _rooms = rooms,
       _teams = teams,
       _clock = clock,
       _owners = owners;

  final GroupRepository _groups;
  final FriendDuelStore _rooms;
  final FriendDuelTeamStore _teams;
  final Clock _clock;
  final OwnerNotices _owners;

  /// Adds [userId] to the team [teamId] of the room [duelId]; returns the
  /// room as stored after the seat.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required String teamId,
    required String userId,
  }) async {
    final team = FriendDuelTeamId.tryParse(teamId);
    if (team is Err<FriendDuelTeamId>) {
      return Result.err(team.error);
    }
    final user = UserId.tryParse(userId);
    if (user is Err<UserId>) {
      return Result.err(user.error);
    }
    final player = (user as Ok<UserId>).value;

    final found = await _roomOf(_rooms, principal, duelId);
    if (found is Err<FriendDuel>) {
      return Result.err(found.error);
    }
    final duel = (found as Ok<FriendDuel>).value;
    final member = await _inGroup(_groups, duel, principal.userId);
    if (member is Err<bool>) {
      return Result.err(member.error);
    }
    if (!(member as Ok<bool>).value) {
      return const Result.err(_notFound);
    }
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.status != FriendDuelStatus.gathering) {
      return const Result.err(_notGathering);
    }

    final read = await _teamOf(
      _teams,
      duel.id,
      (team as Ok<FriendDuelTeamId>).value,
    );
    if (read is Err<FriendDuelTeam>) {
      return Result.err(read.error);
    }
    final target = (read as Ok<FriendDuelTeam>).value;
    if (target.leaderId != principal.userId) {
      return const Result.err(_notLeader);
    }
    if (player == duel.creatorId && principal.userId != duel.creatorId) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.organizer_leads_own_team',
          "The room's organizer leads their own team",
        ),
      );
    }
    final invited = await _inGroup(_groups, duel, player);
    if (invited is Err<bool>) {
      return Result.err(invited.error);
    }
    if (!(invited as Ok<bool>).value) {
      return const Result.err(
        AppError.authorization(
          'friend_duel.not_group_member',
          "The player is not a member of the room's group",
        ),
      );
    }

    final seated = await _teams.addTeamPlayer(
      duelId: duel.id,
      teamId: target.id,
      userId: player,
      at: _clock.nowUtc(),
    );
    if (seated is Ok<FriendDuel> &&
        seated.value.status == FriendDuelStatus.awaitingApproval) {
      final text = friendDuelFullText(seated.value);
      await _owners.tell(title: text.title, body: text.body);
    }
    return seated;
  }
}

/// Use-case: a player is taken out of a team before the owner reviews the
/// room, by the team's leader or by themselves (plan section 16, tmd05).
///
/// Allowed while the room is gathering or waiting for the owner. The leader
/// stays in their team (`friend_duel.leader_cannot_leave`). Who removes
/// themselves need not still be in the group, as in an individual room.
///
/// Never throws; returns a typed [Result].
final class RemoveFriendDuelTeamMember {
  /// Creates the use-case over its collaborators.
  const RemoveFriendDuelTeamMember({
    required GroupRepository groups,
    required FriendDuelStore rooms,
    required FriendDuelTeamStore teams,
    required Clock clock,
  }) : _groups = groups,
       _rooms = rooms,
       _teams = teams,
       _clock = clock;

  final GroupRepository _groups;
  final FriendDuelStore _rooms;
  final FriendDuelTeamStore _teams;
  final Clock _clock;

  /// Takes [userId] out of the team [teamId] of the room [duelId]; returns
  /// the room as stored after the departure.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required String teamId,
    required String userId,
  }) async {
    final team = FriendDuelTeamId.tryParse(teamId);
    if (team is Err<FriendDuelTeamId>) {
      return Result.err(team.error);
    }
    final user = UserId.tryParse(userId);
    if (user is Err<UserId>) {
      return Result.err(user.error);
    }
    final player = (user as Ok<UserId>).value;

    final found = await _roomOf(_rooms, principal, duelId);
    if (found is Err<FriendDuel>) {
      return Result.err(found.error);
    }
    final duel = (found as Ok<FriendDuel>).value;
    final self = player == principal.userId;
    if (!self) {
      final member = await _inGroup(_groups, duel, principal.userId);
      if (member is Err<bool>) {
        return Result.err(member.error);
      }
      if (!(member as Ok<bool>).value) {
        return const Result.err(_notFound);
      }
    }
    final closed = _closed(duel);
    if (closed != null) {
      return Result.err(closed);
    }
    if (duel.status != FriendDuelStatus.gathering &&
        duel.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_leavable',
          'The room can no longer be left',
        ),
      );
    }

    final read = await _teamOf(
      _teams,
      duel.id,
      (team as Ok<FriendDuelTeamId>).value,
    );
    if (read is Err<FriendDuelTeam>) {
      return Result.err(read.error);
    }
    final target = (read as Ok<FriendDuelTeam>).value;
    if (!self && target.leaderId != principal.userId) {
      return const Result.err(_notLeader);
    }
    if (player == target.leaderId) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.leader_cannot_leave',
          'The leader stays in the team',
        ),
      );
    }

    return _teams.removeTeamPlayer(
      duelId: duel.id,
      teamId: target.id,
      userId: player,
      at: _clock.nowUtc(),
    );
  }
}
