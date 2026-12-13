/// Port for the teams of a friend duel team room
/// (docs/handoff/friends-duels-plan.md section 16; table
/// `gamification.friend_duel_teams` and the `team_id` of
/// `friend_duel_members`, migration 0242).
///
/// The room itself is read through `FriendDuelStore`. The Postgres adapter
/// comes with tmd07.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
library;

// NKtmd05
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Stores and reads the teams of a team room and their players.
abstract interface class FriendDuelTeamStore {
  /// The teams of the room [duelId], oldest first.
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId);

  /// Writes [team] (with no seat), its leader's row of
  /// `friend_duel_members` and the `joined` row of `friend_duel_actions`, in
  /// one transaction that locks the room's row first.
  ///
  /// The adapter re-checks, under the lock, what the use-case read before it,
  /// and maps each refusal to a typed error:
  ///
  /// * the room is missing or deleted -> `friend_duel.not_found`;
  ///   suspended -> `friend_duel.suspended`; no longer gathering ->
  ///   `friend_duel.not_gathering`;
  /// * every team is opened -> `friend_duel.teams_full`;
  /// * the last team is the organizer's and someone else takes it ->
  ///   `friend_duel.organizer_team_reserved`: the database lets a room leave
  ///   gathering only when its organizer leads a team;
  /// * another team of the room has the name ->
  ///   `friend_duel.team_name_taken`;
  /// * the leader already leads a team -> `friend_duel.already_leads_team`;
  ///   already plays in the room -> `friend_duel.already_member`; is not in
  ///   the room's group -> `friend_duel.not_group_member`.
  Future<Result<void>> openTeam(FriendDuelTeam team);

  /// Seats [userId] in the team [teamId] at [at] (UTC) and logs `joined`, in
  /// one transaction that locks the room's row first. When he takes the last
  /// seat of the room, the same transaction moves it to `awaiting_approval`
  /// and logs `filled`. Returns the room as stored after the seat.
  ///
  /// Refusals as [openTeam], and: the team is at its size ->
  /// `friend_duel.team_full`.
  Future<Result<FriendDuel>> addTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  });

  /// Takes [userId] out of the team [teamId] at [at] (UTC) and logs `left`,
  /// in one transaction that locks the room's row first. A room that was
  /// `awaiting_approval` moves back to `gathering` in the same transaction.
  /// Returns the room as stored after the departure.
  ///
  /// He is not in that team -> `friend_duel.not_member`; the room is past
  /// its review -> `friend_duel.not_leavable`.
  Future<Result<FriendDuel>> removeTeamPlayer({
    required FriendDuelId duelId,
    required FriendDuelTeamId teamId,
    required UserId userId,
    required DateTime at,
  });

  // NKtmd06
  /// The players of each team of the room [duelId], by team id; a team with
  /// no player is absent.
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  );

  /// Approves the full team room [duelId] for the owner [by] at [at] (UTC),
  /// with the draw already made: [seats] (every team once) and [turns] (a
  /// shuffle of `1` to the number of teams minus 1). One transaction that
  /// locks the room's row first writes each team's seat, then the room's
  /// `turns`, `status = 'running'`, `approved_by` and `approved_at`, then
  /// `approved` to `friend_duel_actions`. Returns the room as stored.
  ///
  /// Refusals as `FriendDuelStore.approve`; `friend_duel.players_changed`
  /// when the room's teams are not exactly the teams of [seats].
  Future<Result<FriendDuel>> approveTeamRoom({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
    required List<FriendDuelTeamSeat> seats,
    required List<int> turns,
  });

  // NKtmd09d3
  /// The champion team stored for the room [duelId]; null while it has none
  /// or when there is no such room.
  Future<Result<FriendDuelTeamId?>> championTeamOf(FriendDuelId duelId);

  // NKtmd08
  /// Finishes the team room [duelId] with its champion team [champion]: the
  /// status `finished` and `champion_team_id` in one update, under the room's
  /// lock. Returns the room as stored.
  ///
  /// The room is missing or deleted -> `friend_duel.not_found`; suspended ->
  /// `friend_duel.suspended`; has no teams -> `friend_duel.not_team_room`; is
  /// not in its final -> `friend_duel.not_in_final`; [champion] is not one of
  /// its teams -> `friend_duel.team_not_found`.
  Future<Result<FriendDuel>> finishTeamRoom({
    required FriendDuelId duelId,
    required FriendDuelTeamId champion,
  });
}
