import 'package:application/src/admin/ports/owner_phone_reader.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The owner's accounts an admin without an owner seat does not see in the
/// admin lists (NK453, decided by the owner on 2026-12-24): every account
/// seen on a phone of the primary owner, other than the primary owner's own,
/// now or later. An owner seat sees every account. The caller's own account
/// is never concealed from himself.
///
/// It fails closed: a failed seat lookup conceals, and a failed phone read
/// is an error, so no list is served unfiltered. Never throws.
final class ConcealOwnerAccounts {
  /// Creates the use-case over its collaborators.
  const ConcealOwnerAccounts({
    required OwnerPhoneReader phones,
    required OwnerNotices owners,
  }) : _phones = phones,
       _owners = owners;

  /// Conceals nothing: the default of a test root that wired no seats.
  const ConcealOwnerAccounts.none() : _phones = null, _owners = null;

  final OwnerPhoneReader? _phones;
  final OwnerNotices? _owners;

  /// The accounts [principal] must not be shown. The caller has already
  /// passed the admin gate of the list it filters.
  Future<Result<Set<UserId>>> concealedFrom(AuthenticatedUser principal) async {
    final OwnerPhoneReader? phones = _phones;
    final OwnerNotices? owners = _owners;
    if (phones == null || owners == null) return const Result.ok(<UserId>{});
    final bool seated = switch (await owners.isOwner(principal.userId)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (seated) return const Result.ok(<UserId>{});
    return switch (await phones.accountsOnOwnerPhones()) {
      Ok<Set<UserId>>(:final value) => Result.ok(
        value.difference(<UserId>{principal.userId}),
      ),
      Err<Set<UserId>>(:final error) => Result.err(error),
    };
  }

  /// Refuses [targetUserId] as an account that does not exist when
  /// [principal] may not be shown it (NK453b). A non-admin and a malformed
  /// id are left to the use-case behind the route.
  Future<Result<void>> guardTarget({
    required AuthenticatedUser principal,
    required String targetUserId,
  }) async {
    final role = Authorization.requireRole(principal, PlatformRole.admin);
    if (role is Err<AuthenticatedUser>) return const Result.ok(null);
    final parsed = UserId.tryParse(targetUserId);
    if (parsed is Err<UserId>) return const Result.ok(null);
    final String target = (parsed as Ok<UserId>).value.value.toLowerCase();
    return switch (await concealedFrom(principal)) {
      Err<Set<UserId>>(:final error) => Result.err(error),
      Ok<Set<UserId>>(:final value) =>
        value.any((id) => id.value.toLowerCase() == target)
            ? const Result.err(
                AppError.invariant('admin.user_not_found', 'No such user'),
              )
            : const Result.ok(null),
    };
  }

  /// [users] without the [concealed] accounts, in the same order.
  static List<User> visible(List<User> users, Set<UserId> concealed) => [
    for (final User user in users)
      if (!concealed.contains(user.id)) user,
  ];

  /// Whether a group of accounts is still listed: always when nothing in it
  /// is concealed, otherwise only while two of them are left.
  static bool keepsGroup(List<User> users, Set<UserId> concealed) {
    final int left = visible(users, concealed).length;
    return left == users.length || left > 1;
  }
}
