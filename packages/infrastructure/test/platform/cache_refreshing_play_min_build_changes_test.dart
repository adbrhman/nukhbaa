import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/platform/cache_refreshing_play_min_build_changes.dart';
import 'package:infrastructure/src/platform/cached_app_update_policy_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// The Play row behind both the cache and the change store.
final class _Row implements AppUpdatePolicyStore, PlayMinBuildChangeStore {
  int? value = 800;
  int reads = 0;
  bool failing = false;
  final List<String> changes = [];

  @override
  Future<Result<int?>> minSupportedBuild() async {
    reads++;
    return Result.ok(value);
  }

  @override
  Future<Result<int?>> setMinSupportedBuild({
    required int? buildNumber,
    required UserId by,
  }) async => throw StateError('a Play change must go through change');

  @override
  Future<Result<int?>> change({
    required int? buildNumber,
    required UserId by,
    required String reason,
  }) async {
    if (failing) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    changes.add('$buildNumber|${by.value}|$reason');
    value = buildNumber;
    return Result.ok(value);
  }
}

const UserId _owner = UserId('00000000-0000-4000-8000-0000000000a1');

/// The cache the gate reads follows an owner's Play change at once
/// (sec02d1).
void main() {
  test('a change is held at once by the cache the gate reads', () async {
    final row = _Row();
    final cache = CachedAppUpdatePolicyStore(row);
    await cache.minSupportedBuild();
    final store = CacheRefreshingPlayMinBuildChanges(row, cache);

    final result = await store.change(
      buildNumber: 900,
      by: _owner,
      reason: 'raised',
    );

    expect((result as Ok<int?>).value, 900);
    expect(row.changes, ['900|${_owner.value}|raised']);
    expect(((await cache.minSupportedBuild()) as Ok<int?>).value, 900);
    expect(row.reads, 1);
  });

  test('a clear is held as no minimum', () async {
    final row = _Row();
    final cache = CachedAppUpdatePolicyStore(row);
    await cache.minSupportedBuild();

    await CacheRefreshingPlayMinBuildChanges(
      row,
      cache,
    ).change(buildNumber: null, by: _owner, reason: 'taken back');

    expect(((await cache.minSupportedBuild()) as Ok<int?>).value, isNull);
    expect(row.reads, 1);
  });

  test('a failed change drops what is held', () async {
    final row = _Row();
    final cache = CachedAppUpdatePolicyStore(row);
    await cache.minSupportedBuild();
    row.failing = true;

    final result = await CacheRefreshingPlayMinBuildChanges(
      row,
      cache,
    ).change(buildNumber: 900, by: _owner, reason: 'raised');

    expect(result, isA<Err<int?>>());
    row.failing = false;
    row.value = 850;
    expect(((await cache.minSupportedBuild()) as Ok<int?>).value, 850);
    expect(row.reads, 2);
  });
}
