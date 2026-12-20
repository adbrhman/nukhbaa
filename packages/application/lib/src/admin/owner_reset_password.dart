import 'dart:math';

import 'package:application/src/admin/ports/account_password_setter.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/identity/ports/user_directory.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The temporary password an owner seat just set for an account, shown to
/// him once (script 439).
final class IssuedTemporaryPassword {
  /// Creates the result.
  const IssuedTemporaryPassword({required this.email, required this.password});

  /// The address of the account the password belongs to, whole.
  final String? email;

  /// The temporary password. Shown once; never kept.
  final String password;
}

/// Makes a temporary password: [length] characters out of an alphabet
/// without the look-alikes (`0 O o`, `1 l I`), at least one of each kind,
/// drawn from a secure source.
String generateTemporaryPassword({Random? random, int length = 14}) {
  const String upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  const String lower = 'abcdefghijkmnpqrstuvwxyz';
  const String digits = '23456789';
  const String all = upper + lower + digits;
  final Random rng = random ?? Random.secure();
  final List<String> chars = <String>[
    upper[rng.nextInt(upper.length)],
    lower[rng.nextInt(lower.length)],
    digits[rng.nextInt(digits.length)],
    for (var i = 3; i < length; i++) all[rng.nextInt(all.length)],
  ]..shuffle(rng);
  return chars.join();
}

/// The owner's reset of a lost password (script 439, asked by the owner on
/// 2026-12-20): he picks an account from the app, the server sets a fresh
/// temporary password for it, and the owner hands it over in private.
///
/// Only an owner -- an active admin holding an owner seat, primary or
/// backup ([OwnerNotices.isOwner]) -- may reset; anyone else is refused (`admin.owner_only`). No
/// owner seat is reset this way (`admin.cannot_reset_owner`): a seat holder
/// uses the e-mail reset, so one seat cannot take over another. A failed
/// seat lookup refuses. The password comes from the server, never from the
/// caller, and is neither kept nor logged: the owners' audit log keeps
/// only the method, the path (with the account id) and the status.
///
/// Never throws.
final class OwnerResetPassword {
  /// Creates the use-case over its collaborators.
  OwnerResetPassword({
    required AccountPasswordSetter setter,
    required UserDirectory users,
    required OwnerNotices owner,
    String Function()? newPassword,
  }) : _setter = setter,
       _users = users,
       _owner = owner,
       _newPassword = newPassword ?? generateTemporaryPassword;

  final AccountPasswordSetter _setter;
  final UserDirectory _users;
  final OwnerNotices _owner;
  final String Function() _newPassword;

  /// Sets a new temporary password for the account [targetUserId].
  Future<Result<IssuedTemporaryPassword>> reset({
    required AuthenticatedUser principal,
    required String targetUserId,
  }) async {
    final Result<AuthenticatedUser> role = Authorization.requireRole(
      principal,
      PlatformRole.admin,
    );
    if (role is Err<AuthenticatedUser>) return Result.err(role.error);
    final bool seated = switch (await _owner.isOwner(principal.userId)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (!seated) {
      return const Result.err(
        AppError.invariant(
          'admin.owner_only',
          'إعادة تعيين كلمة المرور للمشرف المالك وحده.',
        ),
      );
    }

    final Result<UserId> parsed = UserId.tryParse(targetUserId);
    if (parsed is Err<UserId>) return Result.err(parsed.error);
    final UserId target = (parsed as Ok<UserId>).value;

    final bool targetSeated = switch (await _owner.isOwner(target)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => true,
    };
    if (targetSeated) {
      return const Result.err(
        AppError.invariant(
          'admin.cannot_reset_owner',
          'لا تُعاد كلمة مرور حساب المالك من هنا؛ يستعيدها بالبريد.',
        ),
      );
    }

    final Result<User?> found = await _users.findUser(target);
    if (found is Err<User?>) return Result.err(found.error);
    final User? user = (found as Ok<User?>).value;
    if (user == null) {
      return const Result.err(
        AppError.invariant('admin.user_not_found', 'No such user'),
      );
    }

    final String password = _newPassword();
    final Result<void> written = await _setter.setPassword(target, password);
    if (written is Err<void>) return Result.err(written.error);
    return Result.ok(
      IssuedTemporaryPassword(email: user.email, password: password),
    );
  }
}
