import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:shared/shared.dart';

/// Holds the state of a FINISHED cup for the scheduled h2h jobs (egr14a).
///
/// A month whose titles are all stored no longer changes, yet every tick
/// read its entries, stages, pairs and titles again, several times. Only
/// such a state is held: a cup still playing is read every time. A write
/// through this store drops what is held, so does [forget] (an edit in the
/// SQL Editor), and [ttl] bounds anything neither saw.
final class CachedFinishedH2hCupStore implements H2hCupStore {
  /// Creates the store over [_inner].
  CachedFinishedH2hCupStore(
    this._inner, {
    Duration ttl = const Duration(hours: 6),
    DateTime Function() now = DateTime.now,
  }) : _held = TtlCache<DateTime, H2hCupState>(
         ttl: ttl,
         maxEntries: 8,
         now: now,
       );

  final H2hCupStore _inner;
  final TtlCache<DateTime, H2hCupState> _held;

  /// Drops every held cup.
  void forget() => _held.clear();

  @override
  Future<Result<H2hCupState>> stateOf(DateTime monthStart) async {
    final month = DateTime.utc(monthStart.year, monthStart.month);
    final held = _held.read(month);
    if (held != null) {
      return Result.ok(held);
    }
    final startedAt = _held.generation;
    final found = await _inner.stateOf(monthStart);
    if (found case Ok<H2hCupState>(
      :final value,
    ) when value.titles.length >= H2hCupPolicy.titleCountOf(month)) {
      _held.write(month, value, startedAt: startedAt);
    }
    return found;
  }

  @override
  Future<Result<void>> enter(
    DateTime monthStart,
    List<H2hCupEntry> entries,
  ) async {
    final result = await _inner.enter(monthStart, entries);
    forget();
    return result;
  }

  @override
  Future<Result<void>> schedule({
    required H2hCupStageId id,
    required DateTime monthStart,
    required H2hCupStep step,
    required int attempt,
    required DateTime day,
    required int fixtureCount,
    required List<H2hCupPair> pairs,
  }) async {
    final result = await _inner.schedule(
      id: id,
      monthStart: monthStart,
      step: step,
      attempt: attempt,
      day: day,
      fixtureCount: fixtureCount,
      pairs: pairs,
    );
    forget();
    return result;
  }

  @override
  Future<Result<int>> lock({
    required H2hCupStageId stageId,
    required DateTime day,
  }) async {
    final result = await _inner.lock(stageId: stageId, day: day);
    forget();
    return result;
  }

  @override
  Future<Result<H2hCupStageFigures>> figuresOf(H2hCupStageId stageId) =>
      _inner.figuresOf(stageId);

  @override
  Future<Result<void>> decide({
    required H2hCupStageId stageId,
    required List<H2hCupResult> results,
  }) async {
    final result = await _inner.decide(stageId: stageId, results: results);
    forget();
    return result;
  }

  @override
  Future<Result<void>> crown({
    required DateTime monthStart,
    required int place,
    required UserId? champion,
    required UserId? runnerUp,
    required String how,
  }) async {
    final result = await _inner.crown(
      monthStart: monthStart,
      place: place,
      champion: champion,
      runnerUp: runnerUp,
      how: how,
    );
    forget();
    return result;
  }
}
