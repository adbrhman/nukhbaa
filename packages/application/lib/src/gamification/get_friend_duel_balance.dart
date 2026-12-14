import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_strength_reader.dart';
import 'package:application/src/gamification/ports/friend_duel_team_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKtlg10a
/// Use-case: reads how even the teams of a team room are before it starts.
///
/// **Who reads** is who reads the room (`GetFriendDuel`): every member of the
/// group, and a player who left it. Anybody else, and a room that is missing
/// or deleted, is `friend_duel.not_found`.
///
/// The arithmetic is `FriendDuelBalancePolicy`; a team's strength is the
/// average of its players' points in the month running now.
///
/// There is nothing to compare, and the answer is null, when the room is past
/// its review or fewer than two teams have players.
///
/// Never throws; returns a typed [Result].
final class GetFriendDuelBalance {
  /// Creates the use-case over its collaborators.
  const GetFriendDuelBalance({
    required FriendDuelStore store,
    required GroupRepository groups,
    required FriendDuelTeamStore teams,
    required FriendDuelStrengthReader strengths,
    required Clock clock,
  }) : _store = store,
       _groups = groups,
       _teams = teams,
       _strengths = strengths,
       _clock = clock;

  final FriendDuelStore _store;
  final GroupRepository _groups;
  final FriendDuelTeamStore _teams;
  final FriendDuelStrengthReader _strengths;
  final Clock _clock;

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _notTeamRoom = AppError.invariant(
    'friend_duel.not_team_room',
    'Only a team room has teams to balance',
  );

  /// Reads the balance of the room [duelId] for [principal].
  Future<Result<FriendDuelBalance?>> call({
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

    final membership = await _groups.findMembership(
      duel.groupId,
      principal.userId,
    );
    if (membership is Err<GroupMembership?>) {
      return Result.err(membership.error);
    }
    if ((membership as Ok<GroupMembership?>).value == null) {
      final seated = await _store.playersOf(id);
      if (seated is Err<List<UserId>>) {
        return Result.err(seated.error);
      }
      if (!(seated as Ok<List<UserId>>).value.contains(principal.userId)) {
        return const Result.err(_notFound);
      }
    }

    if (duel.mode != FriendDuelMode.teams) {
      return const Result.err(_notTeamRoom);
    }
    if (duel.status != FriendDuelStatus.gathering &&
        duel.status != FriendDuelStatus.awaitingApproval) {
      return const Result.ok(null);
    }

    final listed = await _teams.teamsOf(id);
    if (listed is Err<List<FriendDuelTeam>>) {
      return Result.err(listed.error);
    }
    final rostered = await _teams.rostersOf(id);
    if (rostered is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return Result.err(rostered.error);
    }
    final rosters = (rostered as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    // Oldest team first, as the store lists them.
    final manned = <FriendDuelTeamId, List<UserId>>{
      for (final team in (listed as Ok<List<FriendDuelTeam>>).value)
        if (rosters[team.id] case final List<UserId> players
            when players.isNotEmpty)
          team.id: players,
    };
    if (manned.length < FriendDuelTeamPolicy.minTeams) {
      return const Result.ok(null);
    }

    final read = await _strengths.currentPointsOf(
      players: [for (final players in manned.values) ...players],
      at: _clock.nowUtc(),
    );
    if (read is Err<Map<UserId, int>>) {
      return Result.err(read.error);
    }
    final points = (read as Ok<Map<UserId, int>>).value;
    return FriendDuelBalancePolicy.assess({
      for (final MapEntry(:key, :value) in manned.entries)
        key: [for (final player in value) points[player] ?? 0],
    });
  }
}
