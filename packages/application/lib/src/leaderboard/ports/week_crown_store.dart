/// Read port for the week's automatic crowning (script 416): where a week
/// stands, which of its results still need their points scored again, and
/// when a result of it was last written.
///
/// The month keeps this in read-only database functions (migration 0199);
/// the week reads it through its own parameterised queries, so migration
/// 0231 stays as it is. The adapter only reports; when to crown is
/// `AutoCrownWeeks`'.
///
/// General contract: MUST NOT throw; infrastructure failures are
/// [ErrorKind.transient].
library;

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NK416_01

/// Where a week stands for its crowning, over the fixtures its board sums:
/// every shown, non-test fixture whose kickoff falls inside the week.
final class WeekCrownState {
  /// Creates the state.
  const WeekCrownState({
    required this.fixtures,
    required this.waiting,
    required this.skipped,
    required this.rescore,
    this.waitingNames,
    this.skippedNames,
    this.lastResultAt,
  });

  /// How many fixtures the week holds. A week with none is not a contest:
  /// the crowning leaves it alone, silently.
  final int fixtures;

  /// Matches without a result that may still be played or still have their
  /// result coming: the crowning waits for them.
  final int waiting;

  /// Their names, by kickoff (the first ten).
  final String? waitingNames;

  /// Matches without a result that do not count: postponed or cancelled.
  final int skipped;

  /// Their names, by kickoff (the first ten).
  final String? skippedNames;

  /// The latest write of any of the week's results (UTC), or null.
  final DateTime? lastResultAt;

  /// Results whose points are not all in yet (at most 50).
  final int rescore;
}

/// The store behind the week's automatic crowning.
abstract interface class WeekCrownStore {
  /// Where [week] stands at [now]. A match without a result counts as
  /// postponed [postponedAfter] after its kickoff.
  Future<Result<WeekCrownState>> stateOf({
    required WeekWindow week,
    required DateTime now,
    required Duration postponedAfter,
  });

  /// The results of [week] whose points are not all in (at most 50, oldest
  /// kickoff first).
  Future<Result<List<FixtureRef>>> toRescore(WeekWindow week);

  /// The latest write of a result of [week] made after [since] (UTC), or
  /// null when there is none.
  Future<Result<DateTime?>> resultsWrittenAfter({
    required WeekWindow week,
    required DateTime since,
  });
}
