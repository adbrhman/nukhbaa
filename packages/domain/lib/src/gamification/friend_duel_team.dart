import 'package:domain/src/competition/competition_id.dart';
import 'package:domain/src/gamification/friend_duel_id.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

/// The identity of one team of a friend duel team room -- a row of
/// `gamification.friend_duel_teams` (migration 0242).
final class FriendDuelTeamId extends EntityId {
  /// Creates a [FriendDuelTeamId] from its canonical UUID string.
  const FriendDuelTeamId(super.value);

  /// Parses a [FriendDuelTeamId] from an untrusted [raw] string, returning a
  /// validation [AppError] when it is absent or not a canonical UUID.
  static Result<FriendDuelTeamId> tryParse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const Result.err(
        AppError.validation(
          'gamification.friend_duel_team_id_empty',
          'Friend duel team id is required',
        ),
      );
    }
    if (!uuidPattern.hasMatch(raw)) {
      return const Result.err(
        AppError.validation(
          'gamification.friend_duel_team_id_malformed',
          'Friend duel team id must be a UUID',
        ),
      );
    }
    return Result.ok(FriendDuelTeamId(raw));
  }
}

/// One team of a friend duel team room: its leader, its name and, once the
/// room is approved, its seat in the circle (migration 0242).
///
/// The team only, not its players: those live in
/// `gamification.friend_duel_members`.
///
/// Pure and immutable.
final class FriendDuelTeam {
  /// Rehydrates a team from already-trusted stored fields. A new team from
  /// untrusted input goes through [create].
  const FriendDuelTeam.fromStored({
    required this.id,
    required this.duelId,
    required this.leaderId,
    required this.name,
    required this.slot,
    required this.createdAt,
  });

  /// A new team, with no seat yet, from validated inputs.
  ///
  /// [name] is trimmed and holds 1 to [maxNameLength] characters, counted as
  /// the database counts them (`char_length`, code points); [createdAt] is
  /// UTC. That no other team of the room has the name is the database's rule.
  static Result<FriendDuelTeam> create({
    required FriendDuelTeamId id,
    required FriendDuelId duelId,
    required UserId leaderId,
    required String name,
    required DateTime createdAt,
  }) {
    final trimmed = name.trim();
    final length = trimmed.runes.length;
    if (length == 0) {
      return const Result.err(
        AppError.validation(
          'friend_duel.team_name_empty',
          'Team name is required',
        ),
      );
    }
    if (length > maxNameLength) {
      return const Result.err(
        AppError.validation(
          'friend_duel.team_name_too_long',
          'Team name must be at most $maxNameLength characters',
        ),
      );
    }
    if (!createdAt.isUtc) {
      return const Result.err(
        AppError.validation(
          'friend_duel.time_not_utc',
          'Friend duel times must be provided in UTC',
        ),
      );
    }
    return Result.ok(
      FriendDuelTeam.fromStored(
        id: id,
        duelId: duelId,
        leaderId: leaderId,
        name: trimmed,
        slot: null,
        createdAt: createdAt,
      ),
    );
  }

  /// The longest team name (check `friend_duel_teams_name_len_chk`).
  static const int maxNameLength = 40;

  /// The team's identity.
  final FriendDuelTeamId id;

  /// The room the team plays in. Never changes.
  final FriendDuelId duelId;

  /// The member who opened and fills the team. Never changes.
  final UserId leaderId;

  /// The display name (trimmed, 1 to [maxNameLength] characters).
  final String name;

  /// The team's 0-based seat in the circle; null until the draw.
  final int? slot;

  /// When the team was opened (UTC).
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is FriendDuelTeam &&
      other.id == id &&
      other.duelId == duelId &&
      other.leaderId == leaderId &&
      other.name == name &&
      other.slot == slot &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, duelId, leaderId, name, slot, createdAt);

  @override
  String toString() => 'FriendDuelTeam(${id.value}, "$name")';
}
