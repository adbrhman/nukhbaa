import 'package:application/src/admin/admin_email_access.dart';
import 'package:application/src/admin/ports/user_admin_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Query use-case: browse platform users by an optional case-insensitive
/// display-name or email-contains [search] — the admin "find a user to
/// sanction" flow (admin-only, Security ADR §2.2/§2.3).
///
/// 1. authorize the caller as [PlatformRole.admin];
/// 2. clamp an untrusted [limit] to `[1, maxLimit]`;
/// 3. normalize a blank [search] to `null` (browse-all, still bounded);
/// 4. ask [AdminEmailAccess] whether the caller reads e-mail in full (an
///    owner seat) and delegate to [UserAdminRepository.listUsers] with
///    `exactEmail: !full`.
///
/// Everyone but an owner seat finds an account by e-mail only with the
/// whole address, case ignored; the display-name search stays "contains"
/// for all (R4, decision d5). A failed seat lookup counts as "not an
/// owner".
///
/// An empty match is a legitimate empty result, never an error. Never throws.
final class ListUsers {
  // NKSEC06C_03
  const ListUsers({
    required UserAdminRepository users,
    required AdminEmailAccess emailAccess,
  }) : _users = users,
       _emailAccess = emailAccess;

  final UserAdminRepository _users;
  final AdminEmailAccess _emailAccess;

  static const int defaultLimit = 20;
  static const int maxLimit = 50;

  Future<Result<List<User>>> call({
    required AuthenticatedUser principal,
    String? search,
    int? limit,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.admin);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final trimmed = search?.trim();
    final full = await _emailAccess.mayReadFull(principal);
    return _users.listUsers(
      search: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      exactEmail: !full,
      limit: _clampLimit(limit),
    );
  }

  static int _clampLimit(int? limit) {
    if (limit == null || limit <= 0) return defaultLimit;
    if (limit > maxLimit) return maxLimit;
    return limit;
  }
}
