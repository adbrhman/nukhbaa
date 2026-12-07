import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/platform/cached_app_update_policy_store.dart';
import 'package:shared/shared.dart';

/// [PlayMinBuildChangeStore] that tells the server's cached copy of the Play
/// minimum what a change did (migration 0234, script sec02d1).
///
/// The gate and `GET /app/latest-build` read the Play minimum through a
/// [CachedAppUpdatePolicyStore]. A Play change goes through the change
/// store, not through that cache, so without this the cache would keep
/// answering with the old figure for up to its time-to-live after an owner
/// changed it. A change that took effect is held at once; one that failed
/// drops what is held, so the next read asks the database.
final class CacheRefreshingPlayMinBuildChanges
    implements PlayMinBuildChangeStore {
  /// Wraps [_inner]; [_cache] is the cache the Play minimum is read through.
  const CacheRefreshingPlayMinBuildChanges(this._inner, this._cache);

  final PlayMinBuildChangeStore _inner;
  final CachedAppUpdatePolicyStore _cache;

  @override
  Future<Result<int?>> change({
    required int? buildNumber,
    required UserId by,
    required String reason,
  }) async {
    final Result<int?> result = await _inner.change(
      buildNumber: buildNumber,
      by: by,
      reason: reason,
    );
    if (result is Ok<int?>) {
      _cache.hold(result.value);
    } else {
      _cache.forget();
    }
    return result;
  }
}
