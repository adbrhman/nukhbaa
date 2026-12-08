import 'package:shared/shared.dart';

/// Read-only push targets for active platform administrators.
///
/// The infrastructure adapter resolves this from the canonical
/// `identity.users.role = 'admin'` guard and the device-token table, so a
/// caller never supplies an arbitrary recipient list.
abstract interface class AdminPushTargetReader {
  /// Returns the current FCM tokens belonging only to active administrators.
  Future<Result<List<String>>> tokensForActiveAdmins();
}

/// Read-only push targets for the owner seats (decision d7, sec09), kept
/// apart from [AdminPushTargetReader]: what goes to owners alone never
/// reaches another admin.
abstract interface class OwnerPushTargetReader {
  /// Returns the current FCM tokens of the owner seats that can act.
  Future<Result<List<String>>> tokensForActiveOwners();
}
