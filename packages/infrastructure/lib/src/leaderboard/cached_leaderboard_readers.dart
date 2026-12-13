import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/read_coalescer.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:shared/shared.dart';

/// Short-lived, in-process caches in front of the two leaderboard sums.
///
/// Standings only change when a result is scored, yet every open of the
/// leaderboard tab asked the database to re-sum them. Holding a successful
/// answer for a few seconds turns a burst of opens into one query. Failures
/// are never cached, so a transient error is retried on the next open. The
/// price is that a freshly scored result can take up to [ttl] to show.
///
/// The cache lives in this server process only; it is a performance layer,
/// never a source of truth. Reads that arrive while the same answer is
/// loading share that load ([ReadCoalescer]).
final class _TtlCache<K, V> {
  _TtlCache({
    required this.ttl,
    required this.maxEntries,
    required DateTime Function() now,
  }) : _now = now;

  final Duration ttl;
  final int maxEntries;
  final DateTime Function() _now;
  final Map<K, (DateTime, V)> _entries = <K, (DateTime, V)>{};

  V? read(K key) {
    final hit = _entries[key];
    if (hit == null) {
      return null;
    }
    if (_now().difference(hit.$1) >= ttl) {
      _entries.remove(key);
      return null;
    }
    return hit.$2;
  }

  void write(K key, V value) {
    _entries.remove(key);
    while (_entries.length >= maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    _entries[key] = (_now(), value);
  }
}

/// Caches [FixtureTotalsReader] answers per exact fixture set (the month
/// board and each day board are different sets, so they never collide).
///
/// egr10: held 10 minutes and dropped by [forget] on every score or result
/// write, so the ttl only bounds what no write announces, such as a
/// suspended or hidden account. **For display only.**
final class CachedFixtureTotalsReader implements FixtureTotalsReader {
  /// Wraps [inner]; [now] is injectable for tests.
  CachedFixtureTotalsReader(
    this._inner, {
    Duration ttl = const Duration(minutes: 10),
    int maxEntries = 64,
    DateTime Function() now = DateTime.now,
  }) : _cache = TtlCache<String, List<ParticipantFixtureTotals>>(
         ttl: ttl,
         maxEntries: maxEntries,
         now: now,
       );

  final FixtureTotalsReader _inner;
  final TtlCache<String, List<ParticipantFixtureTotals>> _cache;
  final ReadCoalescer<String, Result<List<ParticipantFixtureTotals>>> _loads =
      ReadCoalescer<String, Result<List<ParticipantFixtureTotals>>>();

  @override
  Future<Result<List<ParticipantFixtureTotals>>> totalsFor(
    List<FixtureRef> fixtures,
  ) async {
    final key = (fixtures.map((fixture) => fixture.value).toList()..sort())
        .join(',');
    final cached = _cache.read(key);
    if (cached != null) {
      return Result.ok(cached);
    }
    final startedAt = _cache.generation;
    return _loads.run('$startedAt|$key', () async {
      final result = await _inner.totalsFor(fixtures);
      if (result is Ok<List<ParticipantFixtureTotals>>) {
        _cache.write(key, result.value, startedAt: startedAt);
      }
      return result;
    });
  }

  /// Drops every held sum; a load already running is not kept.
  void forget() => _cache.clear();
}

/// Caches [WeekFixtureReader] answers per exact span.
///
/// A span's fixtures change only when a match is added, hidden or moved, so
/// a minute is enough to turn the week board's two span reads (the week and
/// its tie-break span) from one query per open into one per minute. The key
/// is the span's two instants in UTC, so one week always lands on one entry.
///
/// **For display only.** A crowning reads the Postgres reader directly, as
/// the month's crowning does, so it never decides on an answer that is up to
/// the ttl old.
final class CachedWeekFixtureReader implements WeekFixtureReader {
  /// Wraps [inner]; [now] is injectable for tests.
  CachedWeekFixtureReader(
    this._inner, {
    Duration ttl = const Duration(seconds: 60),
    int maxEntries = 16,
    DateTime Function() now = DateTime.now,
  }) : _cache = _TtlCache<String, List<FixtureRef>>(
         ttl: ttl,
         maxEntries: maxEntries,
         now: now,
       );

  final WeekFixtureReader _inner;
  final _TtlCache<String, List<FixtureRef>> _cache;
  final ReadCoalescer<String, Result<List<FixtureRef>>> _loads =
      ReadCoalescer<String, Result<List<FixtureRef>>>();

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    final from = fromAt.toUtc().microsecondsSinceEpoch;
    final to = toAt.toUtc().microsecondsSinceEpoch;
    final key = '$from-$to';
    final cached = _cache.read(key);
    if (cached != null) {
      return Result.ok(cached);
    }
    return _loads.run(key, () async {
      final result = await _inner.fixturesBetween(fromAt: fromAt, toAt: toAt);
      if (result is Ok<List<FixtureRef>>) {
        _cache.write(key, result.value);
      }
      return result;
    });
  }
}

/// Caches [WeekTotalsReader] answers per exact fixture set (a week and its
/// tie-break span are different sets, so they never collide).
///
/// Held and dropped as [CachedFixtureTotalsReader] (egr10). **For display
/// only**: a crowning reads the Postgres reader directly.
final class CachedWeekTotalsReader implements WeekTotalsReader {
  /// Wraps [inner]; [now] is injectable for tests.
  CachedWeekTotalsReader(
    this._inner, {
    Duration ttl = const Duration(minutes: 10),
    int maxEntries = 16,
    DateTime Function() now = DateTime.now,
  }) : _cache = TtlCache<String, List<WeekPlayerTotals>>(
         ttl: ttl,
         maxEntries: maxEntries,
         now: now,
       );

  final WeekTotalsReader _inner;
  final TtlCache<String, List<WeekPlayerTotals>> _cache;
  final ReadCoalescer<String, Result<List<WeekPlayerTotals>>> _loads =
      ReadCoalescer<String, Result<List<WeekPlayerTotals>>>();

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async {
    final key = (fixtures.map((fixture) => fixture.value).toList()..sort())
        .join(',');
    final cached = _cache.read(key);
    if (cached != null) {
      return Result.ok(cached);
    }
    final startedAt = _cache.generation;
    return _loads.run('$startedAt|$key', () async {
      final result = await _inner.totalsByUser(fixtures);
      if (result is Ok<List<WeekPlayerTotals>>) {
        _cache.write(key, result.value, startedAt: startedAt);
      }
      return result;
    });
  }

  /// Drops every held sum; a load already running is not kept.
  void forget() => _cache.clear();
}

/// Caches [SportingSeasonStandingsReader] answers per season.
final class CachedSportingSeasonStandingsReader
    implements SportingSeasonStandingsReader {
  /// Wraps [inner]; [now] is injectable for tests.
  CachedSportingSeasonStandingsReader(
    this._inner, {
    Duration ttl = const Duration(seconds: 60),
    DateTime Function() now = DateTime.now,
  }) : _cache = _TtlCache<int, List<SportingSeasonStanding>>(
         ttl: ttl,
         maxEntries: 4,
         now: now,
       );

  final SportingSeasonStandingsReader _inner;
  final _TtlCache<int, List<SportingSeasonStanding>> _cache;
  final ReadCoalescer<int, Result<List<SportingSeasonStanding>>> _loads =
      ReadCoalescer<int, Result<List<SportingSeasonStanding>>>();

  @override
  Future<Result<List<SportingSeasonStanding>>> standings(
    SportingSeason season,
  ) async {
    final cached = _cache.read(season.startYear);
    if (cached != null) {
      return Result.ok(cached);
    }
    return _loads.run(season.startYear, () async {
      final result = await _inner.standings(season);
      if (result is Ok<List<SportingSeasonStanding>>) {
        _cache.write(season.startYear, result.value);
      }
      return result;
    });
  }
}
