import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:shared/shared.dart';

/// Holds the attendance of finished rounds for the scheduled absence job
/// (egress, script egr06).
///
/// The job runs every 30 minutes and read the attendance of every round of
/// two months each time: about 270 KB a run. A player cannot predict a match
/// after its kickoff, so a round whose last kickoff is [settle] old is held,
/// per round, and only the other rounds are read again. Every other call of
/// [H2hSeatMoveStore] passes straight through; excusals are never held.
///
/// The admin's desk, the manual run and the export keep the plain store. A
/// held round is dropped by [forget] (a fixture hidden or merged, or
/// `ops.cache_epoch` moved). Any other change to it, such as a kickoff the
/// provider moves after the fact, shows after at most the ttl.
final class CachedH2hAttendanceStore implements H2hSeatMoveStore {
  /// Creates the cache over [_inner]; [now] is injectable for tests.
  CachedH2hAttendanceStore(
    this._inner, {
    Duration ttl = const Duration(hours: 6),
    int maxEntries = 256,
    DateTime Function() now = DateTime.now,
  }) : _now = now,
       _held = TtlCache<String, H2hRoundAttendance>(
         ttl: ttl,
         maxEntries: maxEntries,
         now: now,
       );

  /// How long after its last kickoff a round is taken as finished: a
  /// prediction sent just before the kickoff may still be on its way.
  static const Duration settle = Duration(minutes: 30);

  final H2hSeatMoveStore _inner;
  final DateTime Function() _now;
  final TtlCache<String, H2hRoundAttendance> _held;

  /// Drops every held round.
  void forget() => _held.clear();

  @override
  Future<Result<List<H2hRoundAttendance>>> attendance(
    List<H2hRound> rounds,
  ) async {
    final found = <H2hRoundId, H2hRoundAttendance>{};
    final missing = <H2hRound>[];
    for (final round in rounds) {
      final held = round.locked ? _held.read(round.id.value) : null;
      if (held == null) {
        missing.add(round);
      } else {
        found[round.id] = held;
      }
    }
    if (missing.isNotEmpty) {
      final startedAt = _held.generation;
      final loaded = await _inner.attendance(missing);
      if (loaded case Err<List<H2hRoundAttendance>>(:final error)) {
        return Result.err(error);
      }
      for (final row in (loaded as Ok<List<H2hRoundAttendance>>).value) {
        found[row.roundId] = row;
        final last = row.lastKickoff;
        if (last != null && !_now().isBefore(last.add(settle))) {
          _held.write(row.roundId.value, row, startedAt: startedAt);
        }
      }
    }
    return Result.ok(
      List<H2hRoundAttendance>.unmodifiable([
        for (final round in rounds) ?found[round.id],
      ]),
    );
  }

  @override
  Future<Result<List<H2hSeatMove>>> movesOf(DateTime monthStart) =>
      _inner.movesOf(monthStart);

  @override
  Future<Result<Map<H2hRoundId, H2hRoundExcusal>>> excusals(
    List<H2hRound> rounds,
  ) => _inner.excusals(rounds);

  @override
  Future<Result<List<H2hCandidateFacts>>> candidateFacts({
    required DateTime lastDay,
    required List<UserId> users,
  }) => _inner.candidateFacts(lastDay: lastDay, users: users);

  @override
  Future<Result<void>> recordMove({
    required H2hSeatMove move,
    required String logId,
  }) => _inner.recordMove(move: move, logId: logId);

  @override
  Future<Result<bool>> excuse({
    required H2hRoundId roundId,
    required String reason,
    required UserId by,
    required String logId,
  }) => _inner.excuse(roundId: roundId, reason: reason, by: by, logId: logId);

  @override
  Future<Result<bool>> recordWarning({
    required H2hRoundId roundId,
    required UserId userId,
  }) => _inner.recordWarning(roundId: roundId, userId: userId);

  @override
  Future<Result<List<({H2hRoundId roundId, UserId userId, DateTime at})>>>
  warningsOf(List<H2hRound> rounds) => _inner.warningsOf(rounds);

  @override
  Future<Result<List<String>>> pushTokensOf(UserId userId) =>
      _inner.pushTokensOf(userId);
}
