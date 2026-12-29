import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/read_coalescer.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:infrastructure/src/gamification/h2h_round_status_cache.dart';
import 'package:shared/shared.dart';

/// Read-through cache around the head-to-head group sheet (script db03e,
/// 2026-12-11).
///
/// `PostgresH2hSheetReader.sheetOf` was the costliest read of the server
/// (three statements, 248,693 + 32,460 + 14,157 rows in 2.4 hours on
/// 1,287 calls each, `pg_stat_statements` after 0233) and every route that
/// shows a group asked for it again. One shared instance holds a sheet for
/// [ttl] (60 seconds, the owner's decision of 2026-12-11), keyed by the
/// league and by the rounds asked for (number, day, lock, fixture count),
/// and merges concurrent identical reads into one. Since 2026-12-22 the
/// composition root passes 5 minutes (egress, the owner's decision).
///
/// A sheet is dropped by [forget]: the composition root calls it when a
/// fixture score is written and when `ops.cache_epoch` moves. Anything else
/// that changes a sheet (a seat swap, a round lock) shows after at most
/// [ttl]. Only a successful read is held; an error is returned as it came
/// and never kept. `activeDaysOf` and `outcomesOf` pass straight through.
final class CachedH2hSheetReader implements H2hSheetReader, H2hOutcomeReader {
  /// Creates the cache over [sheets] and [outcomes] (one object in
  /// production: `PostgresH2hSheetReader`).
  CachedH2hSheetReader({
    required H2hSheetReader sheets,
    required H2hOutcomeReader outcomes,
    H2hRoundStatusCache? roundStatus,
    Duration ttl = const Duration(seconds: 60),
    int maxEntries = 256,
    DateTime Function() now = DateTime.now,
  }) : _sheets = sheets,
       _outcomes = outcomes,
       _roundStatus = roundStatus,
       _held = TtlCache<String, H2hGroupSheet>(
         ttl: ttl,
         maxEntries: maxEntries,
         now: now,
       );

  final H2hSheetReader _sheets;
  final H2hOutcomeReader _outcomes;
  final H2hRoundStatusCache? _roundStatus;
  final TtlCache<String, H2hGroupSheet> _held;
  final ReadCoalescer<String, Result<H2hGroupSheet>> _loads =
      ReadCoalescer<String, Result<H2hGroupSheet>>();

  /// Drops every held sheet (a score was written, or the cache epoch moved).
  void forget() {
    _held.clear();
    _roundStatus?.forget();
  }

  @override
  Future<Result<H2hGroupSheet>> sheetOf({
    required H2hLeagueId leagueId,
    required List<H2hRound> rounds,
  }) {
    final String key = _keyOf(leagueId, rounds);
    final H2hGroupSheet? cached = _held.read(key);
    if (cached != null) {
      return Future<Result<H2hGroupSheet>>.value(
        Result<H2hGroupSheet>.ok(cached),
      );
    }
    final int startedAt = _held.generation;
    return _loads.run('$startedAt|$key', () async {
      final Result<H2hGroupSheet> found = await _sheets.sheetOf(
        leagueId: leagueId,
        rounds: rounds,
      );
      if (found case Ok<H2hGroupSheet>(:final value)) {
        _held.write(key, value, startedAt: startedAt);
      }
      return found;
    });
  }

  @override
  Future<Result<Map<UserId, int>>> activeDaysOf(DateTime monthStart) =>
      _sheets.activeDaysOf(monthStart);

  @override
  Future<Result<Map<UserId, int>>> outcomesOf(DateTime monthStart) =>
      _outcomes.outcomesOf(monthStart);

  static String _keyOf(H2hLeagueId leagueId, List<H2hRound> rounds) {
    final String parts = rounds
        .map(
          (H2hRound r) =>
              '${r.number}:${r.day.toUtc().toIso8601String()}:'
              '${r.locked ? 1 : 0}:${r.fixtureCount}',
        )
        .join(',');
    return '${leagueId.value.toLowerCase()}|$parts';
  }
}
