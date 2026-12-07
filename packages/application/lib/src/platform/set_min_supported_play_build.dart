/// Use-case: an owner sets or clears the oldest Google Play build the
/// service still supports, for a reason that is kept (migration 0206,
/// script 253; owner-only and recorded since migration 0234, sec02).
library;

import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:application/src/platform/ports/play_min_build_change_store.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Stores [buildNumber] as the oldest supported Play build, or clears it
/// (null), for [reason]. Owner seats only ([OwnerNotices.isOwner]).
///
/// Why only an owner (decision d1, 2026-12-07): every Play app older than
/// the minimum is held behind the update screen, the owners' own included,
/// and nothing in the store lifts it; one wrong number locks every player.
/// A player is refused by the role gate, an admin without an owner seat
/// with `admin.owner_only`, and a failed seat lookup refuses too.
///
/// Unlike the APK minimum ([SetMinSupportedBuild]) the owner types the
/// number: the Play bundle is built by its own run, whose number no APK
/// release carries, and only the owner knows which versionCode Google Play
/// has made live. A number below 1 or above Play's own ceiling
/// ([maxVersionCode]) is refused, `app.play_build_invalid`; a missing,
/// blank or over-long reason ([maxReason]) is refused,
/// `app.play_reason_invalid`; nothing is stored in either case.
///
/// The change and its record (the figure it replaced, the new one, who,
/// when and why) are one transaction in the [PlayMinBuildChangeStore]: when
/// the record cannot be written the minimum does not change.
///
/// Never throws; returns a typed [Result] with the stored minimum.
// NKSEC02D2_01
final class SetMinSupportedPlayBuild {
  /// Creates the use-case over the [changes] store and the owner seats.
  const SetMinSupportedPlayBuild({
    required PlayMinBuildChangeStore changes,
    required OwnerNotices owners,
  }) : _changes = changes,
       _owners = owners;

  final PlayMinBuildChangeStore _changes;
  final OwnerNotices _owners;

  /// The highest versionCode Google Play accepts.
  static const int maxVersionCode = 2100000000;

  /// The longest reason kept (the column's limit, migration 0234).
  static const int maxReason = 200;

  /// Runs the use-case for [principal].
  Future<Result<int?>> call({
    required AuthenticatedUser principal,
    required int? buildNumber,
    required String? reason,
  }) async {
    final Result<AuthenticatedUser> role = Authorization.requireRole(
      principal,
      PlatformRole.admin,
    );
    if (role is Err<AuthenticatedUser>) {
      return Result.err(role.error);
    }
    final bool seated = switch (await _owners.isOwner(principal.userId)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (!seated) {
      return const Result.err(
        AppError.invariant(
          'admin.owner_only',
          'حدّ إصدار Google Play للمالك وحده.',
        ),
      );
    }
    if (buildNumber != null &&
        (buildNumber < 1 || buildNumber > maxVersionCode)) {
      return const Result.err(
        AppError.validation(
          'app.play_build_invalid',
          'اكتب رقم إصدار Google Play صحيحًا أكبر من صفر، أو اتركه فارغًا '
              'لإلغاء الحد.',
        ),
      );
    }
    final String why = (reason ?? '').trim();
    if (why.isEmpty || why.length > maxReason) {
      return const Result.err(
        AppError.validation(
          'app.play_reason_invalid',
          'اكتب سبب تغيير الحد (من حرف إلى 200 حرف).',
        ),
      );
    }
    return _changes.change(
      buildNumber: buildNumber,
      by: principal.userId,
      reason: why,
    );
  }
}
