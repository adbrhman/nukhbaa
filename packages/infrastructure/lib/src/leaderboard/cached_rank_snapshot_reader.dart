import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/read_coalescer.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:shared/shared.dart';

/// Read-through cache around the daily rank snapshot (script egr04).
///
/// The monthly board asked for one row per participant of the latest capture
/// on every open (161 calls and 45,115 rows in about 2.4 hours,
/// `pg_stat_statements`, 2026-12-11), though pg_cron writes that capture only
/// once a day (00:05 UTC, migration 0030). One shared instance holds a
/// season's ranks for [ttl] and merges concurrent identical reads into one.
///
/// The server never writes a snapshot, so no write of its own drops an entry:
/// a new capture shows after at most [ttl]. The composition root also calls
/// [forget] when `ops.cache_epoch` moves. Only a successful read is held (an
/// empty map is one: no capture yet); an error is returned as it came.
final class CachedRankSnapshotReader implements RankSnapshotReader {
  /// Wraps [inner]; [now] is injectable for tests.
  CachedRankSnapshotReader(
    this._inner, {
    Duration ttl = const Duration(minutes: 30),
    int maxEntries = 64,
    DateTime Function() now = DateTime.now,
  }) : _held = TtlCache<String, Map<String, int>>(
         ttl: ttl,
         maxEntries: maxEntries,
         now: now,
       );

  final RankSnapshotReader _inner;
  final TtlCache<String, Map<String, int>> _held;
  final ReadCoalescer<String, Result<Map<String, int>>> _loads =
      ReadCoalescer<String, Result<Map<String, int>>>();

  /// Drops every held snapshot; a load already running is not kept.
  void forget() => _held.clear();

  @override
  Future<Result<Map<String, int>>> latestRanks(SeasonId seasonId) {
    final String key = seasonId.value.toLowerCase();
    final Map<String, int>? cached = _held.read(key);
    if (cached != null) {
      return Future<Result<Map<String, int>>>.value(
        Result<Map<String, int>>.ok(cached),
      );
    }
    final int startedAt = _held.generation;
    return _loads.run('$startedAt|$key', () async {
      final Result<Map<String, int>> found = await _inner.latestRanks(seasonId);
      if (found case Ok<Map<String, int>>(:final value)) {
        // One map serves every caller, so none of them may change it.
        final Map<String, int> ranks = Map<String, int>.unmodifiable(value);
        _held.write(key, ranks, startedAt: startedAt);
        return Result<Map<String, int>>.ok(ranks);
      }
      return found;
    });
  }
}
