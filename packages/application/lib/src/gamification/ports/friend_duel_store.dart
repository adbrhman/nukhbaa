/// Port for the friend duel rooms (docs/handoff/friends-duels-plan.md;
/// tables `gamification.friend_duels`, `friend_duel_members` and
/// `friend_duel_actions`, migration 0235).
///
/// Backed by `PostgresFriendDuelStore` (fdl12). Later steps of the plan add
/// the reads and writes of joining, leaving, cancelling and reviewing a room
/// to this port: fdl06 added the write that opens a room; fdl07 adds the
/// read of a room and the writes of joining and leaving it; fdl08 adds the
/// read of its players and the writes of cancelling, approving and rejecting
/// it.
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

  /// The players of the room [id], in the order they took their seats (the
  /// creator first). Read-only: the owner's review reads it to draw the
  /// seats, and what it reads is checked again by [approve] under the room's
  /// lock. Empty when the room has no players.
  Future<Result<List<UserId>>> playersOf(FriendDuelId id);

  /// Cancels the room [duelId] for its creator [userId] at [at] (UTC): the
  /// status goes to `cancelled` and `cancelled` is written to
  /// `friend_duel_actions`, in one transaction that locks the room's row
  /// first. The players' rows stay. Returns the room as stored after it.
  ///
  /// The use-case decided who may cancel; the adapter re-checks the room
  /// under the lock and maps each refusal to a typed error:
  ///
  /// * the room is missing or deleted -> [ErrorKind.invariant]
  ///   `friend_duel.not_found`;
  /// * the room is suspended -> [ErrorKind.invariant]
  ///   `friend_duel.suspended`;
  /// * the room is neither `gathering` nor `awaiting_approval` ->
  ///   [ErrorKind.invariant] `friend_duel.not_cancellable`.
  Future<Result<FriendDuel>> cancel({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  });

  /// Approves the full room [duelId] for the owner [by] at [at] (UTC), with
  /// the draw already made: [seats] (every player once, the seats `0` to
  /// `size - 1`) and [turns] (the order of the rounds, a shuffle of `1` to
  /// `size - 1`). One transaction that locks the room's row first writes the
  /// seat of each player, then, in one update of the room, `turns`,
  /// `status = 'running'`, `approved_by` and `approved_at`, then `approved`
  /// to `friend_duel_actions`. The order is the database's: the seat trigger
  /// wants the room awaiting approval, and the room trigger wants every seat
  /// drawn and the round order set. The seats and the round order are never
  /// returned. Returns the room as stored after it.
  ///
  /// The draw was made from players read before the lock, so the adapter
  /// re-checks, under it, and maps each refusal to a typed error:
  ///
  /// * the room is missing or deleted -> [ErrorKind.invariant]
  ///   `friend_duel.not_found`;
  /// * the room is suspended -> [ErrorKind.invariant]
  ///   `friend_duel.suspended`;
  /// * the room is not `awaiting_approval` -> [ErrorKind.invariant]
  ///   `friend_duel.not_awaiting_approval`;
  /// * the players of the room are not exactly the players of [seats] (one
  ///   left and another took the seat after the read; the status alone
  ///   would not show it) -> [ErrorKind.invariant]
  ///   `friend_duel.players_changed`, and nothing is written.
  Future<Result<FriendDuel>> approve({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
    required List<H2hDrawSeat> seats,
    required List<int> turns,
  });

  /// Rejects the room [duelId] for the owner [by] at [at] (UTC): the status
  /// goes to `rejected` and `rejected` is written to `friend_duel_actions`,
  /// in one transaction that locks the room's row first. Returns the room as
  /// stored after it.
  ///
  /// The adapter re-checks the room under the lock and maps each refusal to
  /// a typed error:
  ///
  /// * the room is missing or deleted -> [ErrorKind.invariant]
  ///   `friend_duel.not_found`;
  /// * the room is suspended -> [ErrorKind.invariant]
  ///   `friend_duel.suspended`;
  /// * the room is not `awaiting_approval` -> [ErrorKind.invariant]
  ///   `friend_duel.not_awaiting_approval`.
  Future<Result<FriendDuel>> reject({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  });
}
