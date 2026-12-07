import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Whether an admin may read another account's e-mail address in full (R4,
/// decision d5): the owner seats only. Everyone else sees it through
/// `maskEmail`.
///
/// The answer is [OwnerNotices.isOwner] of the caller, and it fails closed:
/// a failed seat lookup, or no seats wired at all
/// ([AdminEmailAccess.alwaysMasked]), means "masked". Callers already
/// require the admin role; this only decides how much of the address that
/// admin gets.
///
/// Never throws on a failed lookup; returns `false` instead.
// NKSEC06B_02
final class AdminEmailAccess {
  /// Creates the access over the owner seats.
  const AdminEmailAccess({required OwnerNotices owners}) : _owners = owners;

  /// An access that masks for everyone, owner seats included. The default of
  /// a test root that wired no seats, so nothing there ever shows an address
  /// in full by accident.
  const AdminEmailAccess.alwaysMasked() : _owners = null;

  final OwnerNotices? _owners;

  /// Whether [principal] holds an owner seat and so reads e-mail addresses in
  /// full. `false` when the seat lookup fails.
  Future<bool> mayReadFull(AuthenticatedUser principal) async {
    final OwnerNotices? owners = _owners;
    if (owners == null) return false;
    final Result<bool> seat = await owners.isOwner(principal.userId);
    return switch (seat) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
  }
}
