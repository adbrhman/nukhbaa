import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/read_coalescer.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:shared/shared.dart';

/// An in-process cache in front of [FixtureScoreRepository.listByFixture].
///
/// A fixture's scores are written once when it is settled (and again only if
/// its result is corrected), yet every open of a history or prediction card
/// read them again, which made this the largest source of rows leaving the
/// database. Every score write passes through [saveFixtureScores] here, so
/// the cached list is dropped the moment it changes; [ttl] only bounds an
/// edit made outside this server.
///
/// Reads that arrive while the same list is loading share that load
/// ([ReadCoalescer]): a fixture is dropped the moment it is scored, which is
/// exactly when every open screen asks for it (2026-10-11, 20:41 UTC).
final class CachedFixtureScoreRepository implements FixtureScoreRepository {
  /// Wraps [inner]; [now] is injectable for tests.
  CachedFixtureScoreRepository(
    this._inner, {
    Duration ttl = const Duration(minutes: 30),
    int maxEntries = 512,
    DateTime Function() now = DateTime.now,
    void Function()? onWritten,
  }) : _onWritten = onWritten,
       _byFixture = TtlCache<String, List<ParticipantFixtureScore>>(
         ttl: ttl,
         maxEntries: maxEntries,
         now: now,
       );

  final FixtureScoreRepository _inner;

  /// Drops every held fixture: a write made outside this server
  /// (CacheEpochWatcher, migration 0194).
  void forget() => _byFixture.clear();

  /// Called after every score write, failed ones too, so a cache built on
  /// the scores elsewhere (a player's own points, script 192) drops them.
  final void Function()? _onWritten;
  final TtlCache<String, List<ParticipantFixtureScore>> _byFixture;
  final ReadCoalescer<String, Result<List<ParticipantFixtureScore>>> _loads =
      ReadCoalescer<String, Result<List<ParticipantFixtureScore>>>();

  @override
  Future<Result<void>> saveFixtureScores(
    List<ParticipantFixtureScore> scores,
  ) async {
    final Result<void> result = await _inner.saveFixtureScores(scores);
    // Evicted on failure too: a write that errored may still have landed.
    for (final String fixtureId in {
      for (final score in scores) score.fixture.value,
    }) {
      _byFixture.remove(fixtureId);
    }
    _onWritten?.call();
    return result;
  }

  @override
  Future<Result<List<ParticipantFixtureScore>>> listByFixture(
    FixtureRef fixture,
  ) async {
    final List<ParticipantFixtureScore>? cached = _byFixture.read(
      fixture.value,
    );
    if (cached != null) {
      return Result.ok(cached);
    }
    final int startedAt = _byFixture.generation;
    return _loads.run('$startedAt|${fixture.value}', () async {
      final Result<List<ParticipantFixtureScore>> result = await _inner
          .listByFixture(fixture);
      if (result case Ok<List<ParticipantFixtureScore>>(:final value)) {
        _byFixture.write(fixture.value, value, startedAt: startedAt);
      }
      return result;
    });
  }

  // db03c2: the batch is held per fixture, in the same cache as
  // [listByFixture] (the same rows: both read scoring.fixture_scores by
  // fixture). A call reads only the fixtures not held, in one query, and
  // holds each of them, a fixture without a score yet as an empty list.
  @override
  Future<Result<List<ParticipantFixtureScore>>> listBySeasonFixtures(
    List<FixtureRef> fixtures,
  ) async {
    final Map<String, FixtureRef> wanted = <String, FixtureRef>{
      for (final FixtureRef fixture in fixtures) fixture.value: fixture,
    };
    final List<ParticipantFixtureScore> found = <ParticipantFixtureScore>[];
    final List<FixtureRef> missing = <FixtureRef>[];
    for (final MapEntry<String, FixtureRef> entry in wanted.entries) {
      final List<ParticipantFixtureScore>? cached = _byFixture.read(entry.key);
      if (cached == null) {
        missing.add(entry.value);
      } else {
        found.addAll(cached);
      }
    }
    if (missing.isEmpty) {
      return Result.ok(found);
    }
    final int startedAt = _byFixture.generation;
    final String key = (missing.map((FixtureRef f) => f.value).toList()..sort())
        .join(',');
    final Result<List<ParticipantFixtureScore>> loaded = await _loads.run(
      'batch|$startedAt|$key',
      () async {
        final Result<List<ParticipantFixtureScore>> result = await _inner
            .listBySeasonFixtures(missing);
        if (result case Ok<List<ParticipantFixtureScore>>(:final value)) {
          final Map<String, List<ParticipantFixtureScore>> byFixture =
              <String, List<ParticipantFixtureScore>>{
                for (final FixtureRef f in missing)
                  f.value.toLowerCase(): <ParticipantFixtureScore>[],
              };
          for (final ParticipantFixtureScore row in value) {
            byFixture[row.fixture.value.toLowerCase()]?.add(row);
          }
          for (final FixtureRef f in missing) {
            _byFixture.write(
              f.value,
              List<ParticipantFixtureScore>.unmodifiable(
                byFixture[f.value.toLowerCase()]!,
              ),
              startedAt: startedAt,
            );
          }
        }
        return result;
      },
    );
    if (loaded case Ok<List<ParticipantFixtureScore>>(:final value)) {
      found.addAll(value);
      return Result.ok(found);
    }
    return loaded;
  }
}
