/// Port for the friend duel rooms (docs/handoff/friends-duels-plan.md;
/// tables `gamification.friend_duels`, `friend_duel_members` and
/// `friend_duel_actions`, migration 0235).
///
/// Backed by `PostgresFriendDuelStore` (fdl12). Later steps of the plan add
/// the reads and writes of joining, leaving, cancelling and reviewing a room
/// to this port: fdl06 added the write that opens a room; fdl07 adds the
/// read of a room and the writes of joining and leaving it.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
library;

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Stores and reads friend duel rooms.
abstract interface class FriendDuelStore {
  /// Writes [duel] (a new room, `gathering`), its creator's seat in
  /// `friend_duel_members` (no slot yet) and the `created` row of
  /// `friend_duel_actions`, in one transaction: a room never exists without
  /// its creator in it.
  ///
  /// The database refuses what the use-case cannot rule out alone, and the
  /// adapter maps each refusal to a typed error:
  ///
  /// * the creator already has an unfinished room (unique index
  ///   `friend_duels_one_open_per_creator`) -> [ErrorKind.invariant]
  ///   `friend_duel.creator_has_open_room`;
  /// * the creator is not in the room's group (trigger constraint
  ///   `friend_duels_creator_in_group`) -> [ErrorKind.authorization]
  ///   `friend_duel.not_group_member`.
  Future<Result<void>> createWithCreator(FriendDuel duel);

  /// Reads the room [id], or null when there is none. A deleted room is
  /// returned as stored ([FriendDuel.isDeleted]); hiding it is the
  /// use-case's.
  Future<Result<FriendDuel?>> findById(FriendDuelId id);

  /// Seats [userId] in the room [duelId] at [at] (UTC): his row of
  /// `friend_duel_members` (no slot yet) and the `joined` row of
  /// `friend_duel_actions`, in one transaction that locks the room's row
  /// first. When he takes the last seat, the same transaction moves the room
  /// to `awaiting_approval` and writes `filled`: the use-case cannot decide
  /// that alone, for two players counted at 8 of 10 would both see a seat
  /// left and the full room would stay gathering. Returns the room as stored
  /// after the seat.
  ///
  /// The adapter re-checks, under the lock, what the use-case read before it,
  /// and maps each refusal to a typed error:
  ///
  /// * the room is missing or deleted -> [ErrorKind.invariant]
  ///   `friend_duel.not_found`;
  /// * the room is suspended -> [ErrorKind.invariant]
  ///   `friend_duel.suspended`;
  /// * the room is not gathering (trigger constraint
  ///   `friend_duel_members_while_gathering`) -> [ErrorKind.invariant]
  ///   `friend_duel.not_gathering`;
  /// * the player is not in the room's group (constraint
  ///   `friend_duel_members_in_group`) -> [ErrorKind.authorization]
  ///   `friend_duel.not_group_member`;
  /// * the room is full (constraint `friend_duel_members_room_full`) ->
  ///   [ErrorKind.invariant] `friend_duel.room_full`;
  /// * the player is already in it (primary key of the members table) ->
  ///   [ErrorKind.invariant] `friend_duel.already_member`.
  Future<Result<FriendDuel>> addPlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  });

  /// Takes [userId] out of the room [duelId] at [at] (UTC): deletes his row
  /// of `friend_duel_members` and writes `left`, in one transaction that
  /// locks the room's row first. A room that was `awaiting_approval` (full,
  /// not yet reviewed) moves back to `gathering` in the same transaction.
  /// Returns the room as stored after the departure.
  ///
  /// Migration 0235 has no guard on deleting a player, so the adapter itself
  /// refuses, under the lock:
  ///
  /// * the room is missing or deleted -> [ErrorKind.invariant]
  ///   `friend_duel.not_found`;
  /// * the room is suspended -> [ErrorKind.invariant]
  ///   `friend_duel.suspended`;
  /// * the room is neither `gathering` nor `awaiting_approval` ->
  ///   [ErrorKind.invariant] `friend_duel.not_leavable`;
  /// * the user is not a player of it -> [ErrorKind.authorization]
  ///   `friend_duel.not_member`.
  ///
  /// The use-case never asks to remove the room's creator.
  Future<Result<FriendDuel>> removePlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  });
}
