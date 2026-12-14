import 'package:domain/src/competition/competition_id.dart';
import 'package:shared/shared.dart';

/// The identity of one tie of a team room's knockout -- a row of
/// `gamification.friend_duel_ties` (migration 0244).
final class FriendDuelTieId extends EntityId {
  /// Creates a [FriendDuelTieId] from its canonical UUID string.
  const FriendDuelTieId(super.value);

  /// Parses a [FriendDuelTieId] from an untrusted [raw] string, returning a
  /// validation [AppError] when it is absent or not a canonical UUID.
  static Result<FriendDuelTieId> tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const Result.err(
        AppError.validation(
          'gamification.friend_duel_tie_id_empty',
          'Friend duel tie id is required',
        ),
      );
    }
    if (!uuidPattern.hasMatch(raw)) {
      return const Result.err(
        AppError.validation(
          'gamification.friend_duel_tie_id_malformed',
          'Friend duel tie id must be a UUID',
        ),
      );
    }
    return Result.ok(FriendDuelTieId(raw));
  }
}
