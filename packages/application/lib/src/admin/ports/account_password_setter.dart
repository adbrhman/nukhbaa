import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Port: sets the sign-in password of an account on the identity provider,
/// on the owner's word (script 439).
///
/// The password is never kept, logged or put in an error by an adapter.
///
/// MUST NOT throw; an infrastructure failure is transient.
abstract interface class AccountPasswordSetter {
  /// Makes [password] the password of the account [target]. A password the
  /// provider refuses is a validation error; an unknown account is
  /// `admin.user_not_found`.
  Future<Result<void>> setPassword(UserId target, String password);
}
