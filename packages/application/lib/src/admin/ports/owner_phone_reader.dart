import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Port for the accounts seen on a phone the primary owner was seen on.
///
/// MUST NOT throw; a driver failure is [ErrorKind.transient].
abstract interface class OwnerPhoneReader {
  /// Every account that shares a phone with the primary owner account, the
  /// primary owner account itself left out.
  Future<Result<Set<UserId>>> accountsOnOwnerPhones();
}
