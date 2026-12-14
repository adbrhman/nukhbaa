import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/join_friend_duel.dart';
import 'package:application/src/gamification/ports/friend_duel_roster_store.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_strength_reader.dart';
import 'package:application/src/gamification/ports/friend_duel_team_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKtlg10c2
const AppError _notFound = AppError.invariant(
  'friend_duel.not_found',
  'There is no such room',
);

/// A team room, its teams (oldest first) and the players of each.
typedef _Squads = ({
  FriendDuel duel,
  List<FriendDuelTeam> teams,
  Map<FriendDuelTeamId, List<UserId>> rosters,
});

/// The squads of the room [duelId], for its organizer only and only before
/// the room is past its review.
Future<Result<_Squads>> _squadsOf({
  required FriendDuelStore rooms,
  required GroupRepository groups,
  required FriendDuelTeamStore teams,
  required AuthenticatedUser principal,
  required String duelId,
}) async {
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
  final membership = await groups.findMembership(
    duel.groupId,
    principal.userId,
  );
  if (membership is Err<GroupMembership?>) {
    return Result.err(membership.error);
  }
  if ((membership as Ok<GroupMembership?>).value == null) {
    return const Result.err(_notFound);
  }
  if (duel.isSuspended) {
    return const Result.err(
      AppError.invariant('friend_duel.suspended', 'The room is suspended'),
    );
  }
  if (duel.mode != FriendDuelMode.teams) {
    return const Result.err(
      AppError.invariant('friend_duel.not_team_room', 'The room has no teams'),
    );
  }
  if (duel.creatorId != principal.userId) {
    return const Result.err(
      AppError.authorization(
        'friend_duel.not_organizer',
        'Only the organizer of the room distributes the players',
      ),
    );
  }
  if (duel.status != FriendDuelStatus.gathering &&
      duel.status != FriendDuelStatus.awaitingApproval) {
    return const Result.err(
      AppError.invariant(
        'friend_duel.teams_locked',
        'The teams can no longer be changed',
      ),
    );
  }
  final listed = await teams.teamsOf(duel.id);
  if (listed is Err<List<FriendDuelTeam>>) {
    return Result.err(listed.error);
  }
  final rostered = await teams.rostersOf(duel.id);
  if (rostered is Err<Map<FriendDuelTeamId, List<UserId>>>) {
    return Result.err(rostered.error);
  }
  return Result.ok((
    duel: duel,
    teams: (listed as Ok<List<FriendDuelTeam>>).value,
    rosters: (rostered as Ok<Map<FriendDuelTeamId, List<UserId>>>).value,
  ));
}

/// Use-case: the organizer of a team room moves one player to another team
/// (owner's decision of 2026-12-14, docs/handoff/two-leg-duels-plan.md).
///
/// A leader never moves. Into a full team the move is a swap: [call] takes
/// the player of that team who goes the other way. A player already in the
/// target team changes nothing.
///
/// Never throws; returns a typed [Result].
final class MoveFriendDuelTeamPlayer {
  /// Creates the use-case over its collaborators.
  const MoveFriendDuelTeamPlayer({
    required FriendDuelStore rooms,
    required GroupRepository groups,
    required FriendDuelTeamStore teams,
    required FriendDuelRosterStore roster,
    required Clock clock,
  }) : _rooms = rooms,
       _groups = groups,
       _teams = teams,
       _roster = roster,
       _clock = clock;

  final FriendDuelStore _rooms;
  final GroupRepository _groups;
  final FriendDuelTeamStore _teams;
  final FriendDuelRosterStore _roster;
  final Clock _clock;

  /// Moves [userId] to the team [teamId] of the room [duelId], sending
  /// [swapWith] of that team back the other way; returns the room.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required String userId,
    required String teamId,
    String? swapWith,
  }) async {
    final user = UserId.tryParse(userId);
    if (user is Err<UserId>) {
      return Result.err(user.error);
    }
    final team = FriendDuelTeamId.tryParse(teamId);
    if (team is Err<FriendDuelTeamId>) {
      return Result.err(team.error);
    }
    UserId? other;
    if (swapWith != null) {
      final parsed = UserId.tryParse(swapWith);
      if (parsed is Err<UserId>) {
        return Result.err(parsed.error);
      }
      other = (parsed as Ok<UserId>).value;
    }
    final player = (user as Ok<UserId>).value;
    final target = (team as Ok<FriendDuelTeamId>).value;

    final read = await _squadsOf(
      rooms: _rooms,
      groups: _groups,
      teams: _teams,
      principal: principal,
      duelId: duelId,
    );
    if (read is Err<_Squads>) {
      return Result.err(read.error);
    }
    final squads = (read as Ok<_Squads>).value;

    FriendDuelTeamId? from;
    for (final MapEntry(:key, :value) in squads.rosters.entries) {
      if (value.contains(player)) {
        from = key;
      }
    }
    if (from == null) {
      return const Result.err(_notMember);
    }
    if (!squads.teams.any((t) => t.id == target)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.team_not_found',
          'There is no such team in the room',
        ),
      );
    }
    if (squads.teams.any((t) => t.leaderId == player)) {
      return const Result.err(_leaderStays);
    }
    if (from == target) {
      return Result.ok(squads.duel);
    }

    final there = squads.rosters[target] ?? const <UserId>[];
    if (other != null) {
      if (!there.contains(other)) {
        return const Result.err(_notMember);
      }
      if (squads.teams.any((t) => t.leaderId == other)) {
        return const Result.err(_leaderStays);
      }
    } else if (there.length >= (squads.duel.teamSize ?? 0)) {
      return const Result.err(
        AppError.invariant('friend_duel.team_full', 'The team is full'),
      );
    }

    return _roster.placePlayers(
      duelId: squads.duel.id,
      placements: {player: target, if (other != null) other: from},
      at: _clock.nowUtc(),
    );
  }

  static const AppError _notMember = AppError.authorization(
    'friend_duel.not_member',
    'The user is not a player of that team',
  );

  static const AppError _leaderStays = AppError.invariant(
    'friend_duel.leader_cannot_leave',
    'The leader stays in the team',
  );
}

/// Use-case: the organizer of a team room has its players distributed by
/// their points of the month running now
/// ([FriendDuelDistributionPolicy]).
///
/// Only the players who change team are written; when nobody does, nothing
/// is.
///
/// Never throws; returns a typed [Result].
final class DistributeFriendDuelTeams {
  /// Creates the use-case over its collaborators.
  const DistributeFriendDuelTeams({
    required FriendDuelStore rooms,
    required GroupRepository groups,
    required FriendDuelTeamStore teams,
    required FriendDuelRosterStore roster,
    required FriendDuelStrengthReader strengths,
    required Clock clock,
  }) : _rooms = rooms,
       _groups = groups,
       _teams = teams,
       _roster = roster,
       _strengths = strengths,
       _clock = clock;

  final FriendDuelStore _rooms;
  final GroupRepository _groups;
  final FriendDuelTeamStore _teams;
  final FriendDuelRosterStore _roster;
  final FriendDuelStrengthReader _strengths;
  final Clock _clock;

  /// Distributes the players of the room [duelId]; returns the room.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
  }) async {
    final read = await _squadsOf(
      rooms: _rooms,
      groups: _groups,
      teams: _teams,
      principal: principal,
      duelId: duelId,
    );
    if (read is Err<_Squads>) {
      return Result.err(read.error);
    }
    final squads = (read as Ok<_Squads>).value;

    final leaders = <FriendDuelTeamId, UserId>{
      for (final team in squads.teams) team.id: team.leaderId,
    };
    final current = <UserId, FriendDuelTeamId>{
      for (final team in squads.teams)
        for (final player in squads.rosters[team.id] ?? const <UserId>[])
          player: team.id,
    };
    final players = [
      for (final player in current.keys)
        if (!leaders.containsValue(player)) player,
    ];
    final now = _clock.nowUtc();
    final points = await _strengths.currentPointsOf(
      players: [...leaders.values, ...players],
      at: now,
    );
    if (points is Err<Map<UserId, int>>) {
      return Result.err(points.error);
    }
    final spread = FriendDuelDistributionPolicy.distribute(
      leaders: leaders,
      players: players,
      points: (points as Ok<Map<UserId, int>>).value,
      teamSize: squads.duel.teamSize ?? 0,
    );
    if (spread is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return Result.err(spread.error);
    }
    final placed = (spread as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    final placements = <UserId, FriendDuelTeamId>{
      for (final MapEntry(:key, :value) in placed.entries)
        for (final player in value)
          if (current[player] != key) player: key,
    };
    if (placements.isEmpty) {
      return Result.ok(squads.duel);
    }
    return _roster.placePlayers(
      duelId: squads.duel.id,
      placements: placements,
      at: now,
    );
  }
}

// NKtlg10d1
/// Use-case: the organizer of a full team room starts the competition, which
/// sends the room to the owner's review (owner's decision of 2026-12-14,
/// docs/handoff/two-leg-duels-plan.md).
///
/// Every team must be at its size with its leader in it. An unbalanced room
/// ([FriendDuelBalancePolicy]) starts only when [call] is given `confirmed`.
/// The owners are told once the room moved; a notice that fails never fails
/// the start.
///
/// Never throws; returns a typed [Result].
final class StartFriendDuelTeamRoom {
  /// Creates the use-case over its collaborators.
  const StartFriendDuelTeamRoom({
    required FriendDuelStore rooms,
    required GroupRepository groups,
    required FriendDuelTeamStore teams,
    required FriendDuelStrengthReader strengths,
    required FriendDuelStartStore starter,
    required Clock clock,
    required OwnerNotices owners,
  }) : _rooms = rooms,
       _groups = groups,
       _teams = teams,
       _strengths = strengths,
       _starter = starter,
       _clock = clock,
       _owners = owners;

  final FriendDuelStore _rooms;
  final GroupRepository _groups;
  final FriendDuelTeamStore _teams;
  final FriendDuelStrengthReader _strengths;
  final FriendDuelStartStore _starter;
  final Clock _clock;
  final OwnerNotices _owners;

  /// Starts the room [duelId]; returns the room.
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required String duelId,
    bool confirmed = false,
  }) async {
    final read = await _squadsOf(
      rooms: _rooms,
      groups: _groups,
      teams: _teams,
      principal: principal,
      duelId: duelId,
    );
    if (read is Err<_Squads>) {
      return Result.err(read.error);
    }
    final squads = (read as Ok<_Squads>).value;
    if (squads.duel.status != FriendDuelStatus.gathering) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_gathering',
          'The room is not gathering players',
        ),
      );
    }

    final manned = <FriendDuelTeamId, List<UserId>>{
      for (final team in squads.teams)
        if (squads.rosters[team.id] case final List<UserId> players
            when players.length == squads.duel.teamSize &&
                players.contains(team.leaderId))
          team.id: players,
    };
    if (manned.length != squads.duel.teamCount) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_full',
          'Every team must be full before the start',
        ),
      );
    }

    final now = _clock.nowUtc();
    final points = await _strengths.currentPointsOf(
      players: [for (final players in manned.values) ...players],
      at: now,
    );
    if (points is Err<Map<UserId, int>>) {
      return Result.err(points.error);
    }
    final scores = (points as Ok<Map<UserId, int>>).value;
    final balance = FriendDuelBalancePolicy.assess({
      for (final MapEntry(:key, :value) in manned.entries)
        key: [for (final player in value) scores[player] ?? 0],
    });
    if (balance is Err<FriendDuelBalance>) {
      return Result.err(balance.error);
    }
    final allowed = FriendDuelBalancePolicy.checkStart(
      balance: (balance as Ok<FriendDuelBalance>).value,
      confirmed: confirmed,
    );
    if (allowed is Err<void>) {
      return Result.err(allowed.error);
    }

    final started = await _starter.startTeamRoom(
      duelId: squads.duel.id,
      by: principal.userId,
      at: now,
    );
    if (started is Ok<FriendDuel>) {
      final text = friendDuelFullText(started.value);
      await _owners.tell(title: text.title, body: text.body);
    }
    return started;
  }
}
