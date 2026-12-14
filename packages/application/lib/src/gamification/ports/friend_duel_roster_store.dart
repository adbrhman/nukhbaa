/// Port for moving the players of a team room between its teams
/// (docs/handoff/two-leg-duels-plan.md, tlg10c).
///
/// The Postgres adapter comes with tlg10c3.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
library;

// NKtlg10c2
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Writes the places of the players of a team room.
abstract interface class FriendDuelRosterStore {
  /// Puts each player of [placements] in the given team of the room
  /// [duelId] at [at] (UTC), all or none, in one transaction that locks the
  /// room's row first. Returns the room as stored.
  ///
  /// The database never changes a player's team (0242): each one leaves and
  /// joins again, keeping the join time. A room that was `awaiting_approval`
  /// is `gathering` only inside the transaction and ends as it was. No row
  /// of `friend_duel_actions` is written.
  ///
  /// The adapter re-checks under the lock: the room is missing or deleted ->
  /// `friend_duel.not_found`; suspended -> `friend_duel.suspended`; has no
  /// teams -> `friend_duel.not_team_room`; is past its review ->
  /// `friend_duel.teams_locked`; a player is not seated in the room ->
  /// `friend_duel.not_member`; leads a team ->
  /// `friend_duel.leader_cannot_leave`; a team is not of the room ->
  /// `friend_duel.team_not_found`; would exceed its size ->
  /// `friend_duel.team_full`; a moved player left the group ->
  /// `friend_duel.not_group_member`.
  Future<Result<FriendDuel>> placePlayers({
    required FriendDuelId duelId,
    required Map<UserId, FriendDuelTeamId> placements,
    required DateTime at,
  });
}

// NKtlg10d1
/// Sends a full team room to the owner's review when its organizer starts it
/// (docs/handoff/two-leg-duels-plan.md, tlg10d). The Postgres adapter is
/// `PostgresFriendDuelTeamStore`.
abstract interface class FriendDuelStartStore {
  /// Moves the gathering team room [duelId] to `awaiting_approval` and logs
  /// `filled` for [by] at [at] (UTC), in one transaction that locks the
  /// room's row first. Returns the room as stored.
  ///
  /// The room is missing or deleted -> `friend_duel.not_found`; suspended ->
  /// `friend_duel.suspended`; no longer gathering ->
  /// `friend_duel.not_gathering`; a team is not full ->
  /// `friend_duel.not_full`.
  Future<Result<FriendDuel>> startTeamRoom({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  });
}
