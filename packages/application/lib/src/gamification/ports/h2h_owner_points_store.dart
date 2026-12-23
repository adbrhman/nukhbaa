import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NK451b
/// Port for the league points the owner adds to a moved player
/// (`gamification.h2h_owner_points`, migration 0251). Append-only: a wrong
/// entry is corrected by a second one with the opposite sign.
///
/// Backed by `PostgresH2hOwnerPointsStore`. An addition is written to the
/// admin log in the same transaction.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result].
abstract interface class H2hOwnerPointsStore {
  /// The players who moved in the month and hold a seat after it.
  Future<Result<List<H2hMovedPlayer>>> movedOf(DateTime monthStart);

  /// Every addition of the month, oldest first.
  Future<Result<List<H2hOwnerPointsEntry>>> entriesOf(DateTime monthStart);

  /// Adds [points] to [userId]. A player who did not move is an
  /// [ErrorKind.invariant] error.
  Future<Result<void>> add({
    required String id,
    required String logId,
    required DateTime monthStart,
    required UserId userId,
    required int points,
    required String reason,
    required UserId by,
  });
}

/// A player the owner may add points to.
final class H2hMovedPlayer {
  /// Creates a player.
  const H2hMovedPlayer({
    required this.userId,
    required this.email,
    required this.displayName,
  });

  /// The account.
  final UserId userId;

  /// Its email, or null when the account has none.
  final String? email;

  /// Its name, or null when it has none.
  final String? displayName;
}

/// One addition of points.
final class H2hOwnerPointsEntry {
  /// Creates an entry.
  const H2hOwnerPointsEntry({
    required this.userId,
    required this.points,
    required this.reason,
    required this.createdAt,
  });

  /// Who got them.
  final UserId userId;

  /// League points; negative takes some back.
  final int points;

  /// Why.
  final String reason;

  /// When.
  final DateTime createdAt;
}
