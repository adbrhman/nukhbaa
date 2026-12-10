import 'package:domain/src/competition/competition_id.dart';
import 'package:shared/shared.dart';

/// The identity of one friend duel room -- a row of
/// `gamification.friend_duels` (migration 0235).
///
/// A value object (Coding Standards ADR, Section 2), canonically a UUID
/// matching that table's primary key. It identifies a ROOM, never a player:
/// a player's place is `(duel_id, user_id)` in
/// `gamification.friend_duel_members`.
final class FriendDuelId extends EntityId {
  /// Creates a [FriendDuelId] from its canonical UUID string.
  const FriendDuelId(super.value);

  /// Parses a [FriendDuelId] from an untrusted [raw] string, returning a
  /// validation [AppError] when it is absent or not a canonical UUID.
  static Result<FriendDuelId> tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const Result.err(
        AppError.validation(
          'gamification.friend_duel_id_empty',
          'Friend duel id is required',
        ),
      );
    }
    if (!uuidPattern.hasMatch(raw)) {
      return const Result.err(
        AppError.validation(
          'gamification.friend_duel_id_malformed',
          'Friend duel id must be a UUID',
        ),
      );
    }
    return Result.ok(FriendDuelId(raw));
  }
}
