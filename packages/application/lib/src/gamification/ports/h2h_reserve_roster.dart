import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Port for the owner's list of reserves (`gamification.h2h_reserves`,
/// migration 0251): read it, add to it and take from it by email.
///
/// Backed by `PostgresH2hReserveRoster`. A change is written to the admin
/// log in the same transaction.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result].
// NK451a
abstract interface class H2hReserveRoster {
  /// The reserves of the month opened by [monthStart], in the order they
  /// were added.
  Future<Result<List<H2hReserveEntry>>> listOf(DateTime monthStart);

  /// Makes the active account of [email] a reserve; false when he already
  /// is one. Refusals are [ErrorKind.invariant] errors.
  Future<Result<bool>> add({
    required DateTime monthStart,
    required String email,
    required UserId by,
    required String logId,
  });

  /// Takes the account of [email] off the month's reserves; false when he
  /// was not one. Refused once round 1 has started.
  Future<Result<bool>> remove({
    required DateTime monthStart,
    required String email,
    required UserId by,
    required String logId,
  });
}

/// One reserve of a month.
final class H2hReserveEntry {
  /// Creates an entry.
  const H2hReserveEntry({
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
