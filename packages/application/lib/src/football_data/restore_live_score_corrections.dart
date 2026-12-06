import 'package:application/src/common/clock.dart';
import 'package:application/src/football_data/ports/live_score_corrections.dart';
import 'package:shared/shared.dart';

/// Loads the corrections an admin made to running scores back into the
/// server's memory when it starts, from the journal they were written to
/// (hard03b, migration 0232), so a deploy during a match no longer forgets
/// them.
///
/// Only the corrections still standing are loaded: the latest action of a
/// fixture when that action is a `set` made within [keepFor], the same span
/// the in-memory store keeps a correction. Run once, before the server
/// answers a request, so it never overwrites a newer correction. Never
/// throws; a journal that cannot be read leaves the store as it was and
/// returns the error, which the caller logs and goes on from.
final class RestoreLiveScoreCorrections {
  /// Creates the use-case. [keepFor] should be the span [corrections] keeps
  /// a correction for.
  const RestoreLiveScoreCorrections({
    required LiveScoreCorrectionJournal journal,
    required LiveScoreCorrections corrections,
    required Clock clock,
    this.keepFor = const Duration(hours: 30),
  }) : _journal = journal,
       _corrections = corrections,
       _clock = clock;

  final LiveScoreCorrectionJournal _journal;
  final LiveScoreCorrections _corrections;
  final Clock _clock;

  /// How far back a correction is still loaded.
  final Duration keepFor;

  /// Puts the standing corrections back; returns how many.
  Future<Result<int>> call() async {
    final standing = await _journal.standing(
      since: _clock.nowUtc().subtract(keepFor),
    );
    if (standing is Err<Map<String, LiveScoreCorrection>>) {
      return Result.err(standing.error);
    }
    final found = (standing as Ok<Map<String, LiveScoreCorrection>>).value;
    found.forEach(_corrections.set);
    return Result.ok(found.length);
  }
}
