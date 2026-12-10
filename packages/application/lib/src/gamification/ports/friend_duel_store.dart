/// Port for the friend duel rooms (docs/handoff/friends-duels-plan.md;
/// tables `gamification.friend_duels`, `friend_duel_members` and
/// `friend_duel_actions`, migration 0235).
///
/// Backed by `PostgresFriendDuelStore` (fdl12). Later steps of the plan add
/// the reads and writes of joining, leaving, cancelling and reviewing a room
/// to this port; this step adds the one write that opens a room.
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
}
