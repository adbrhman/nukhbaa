import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Port for changing the oldest Google Play build the service still
/// supports, together with the record of the change (migration 0234, script
/// sec02c). Implemented in Infrastructure over `ops.app_update_policy` and
/// `ops.play_min_build_changes`.
///
/// Kept apart from [AppUpdatePolicyStore], which the APK minimum shares: a
/// Play change must carry a reason and leave a record, an APK change does
/// not, and widening the shared port would force the APK path to invent one.
abstract interface class PlayMinBuildChangeStore {
  /// Stores [buildNumber] (null clears it) as the Play minimum, set [by] for
  /// [reason], and records the change (the figure it replaced, the new
  /// figure, who, when and why) in the same transaction. Answers the stored
  /// value.
  ///
  /// Fails closed: when the record cannot be written the minimum is not
  /// changed and the error is returned, so no change goes unrecorded.
  Future<Result<int?>> change({
    required int? buildNumber,
    required UserId by,
    required String reason,
  });
}
