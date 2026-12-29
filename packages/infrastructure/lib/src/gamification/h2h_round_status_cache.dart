import 'package:application/application.dart';
import 'package:infrastructure/src/common/read_coalescer.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:shared/shared.dart';

/// The round status of a month, read once for all its groups (h2hp01).
///
/// `PostgresH2hSheetReader.roundStatusSql` depends on the group only through
/// its month, yet a request that reads every group ran it once per group.
/// Concurrent reads are merged, and a successful answer is held for [ttl]:
/// short, because the sheet built from it is cached again above. The key
/// is the rounds asked for, so a newly locked round is read at once, and
/// [forget] drops everything with the sheets (a score or a result written).
final class H2hRoundStatusCache {
  /// Creates the cache; [now] is injectable for tests.
  H2hRoundStatusCache({
    Duration ttl = const Duration(seconds: 10),
    DateTime Function() now = DateTime.now,
  }) : _held = TtlCache<String, List<Map<String, dynamic>>>(
         ttl: ttl,
         maxEntries: 8,
         now: now,
       );

  final TtlCache<String, List<Map<String, dynamic>>> _held;
  final ReadCoalescer<String, Result<List<Map<String, dynamic>>>> _loads =
      ReadCoalescer<String, Result<List<Map<String, dynamic>>>>();

  /// Drops every held status.
  void forget() => _held.clear();

  /// The rows of [rounds]' month: held, in flight, or loaded by [read].
  /// Without rounds the month is unknown, so [read] runs as it is.
  Future<Result<List<Map<String, dynamic>>>> of(
    List<H2hRound> rounds,
    Future<Result<List<Map<String, dynamic>>>> Function() read,
  ) {
    if (rounds.isEmpty) {
      return read();
    }
    final String key = rounds
        .map(
          (H2hRound r) => '${r.id.value}:${r.locked ? 1 : 0}:${r.fixtureCount}',
        )
        .join(',');
    final List<Map<String, dynamic>>? held = _held.read(key);
    if (held != null) {
      return Future<Result<List<Map<String, dynamic>>>>.value(
        Result<List<Map<String, dynamic>>>.ok(held),
      );
    }
    final int startedAt = _held.generation;
    return _loads.run('$startedAt|$key', () async {
      final Result<List<Map<String, dynamic>>> found = await read();
      if (found case Ok<List<Map<String, dynamic>>>(:final value)) {
        _held.write(key, value, startedAt: startedAt);
      }
      return found;
    });
  }
}
