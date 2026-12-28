import 'dart:async';

import 'package:application/application.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/scheduler/job_failure.dart';
import 'package:server/scheduler/phased_timer.dart';
import 'package:server/scheduler/single_flight.dart';
import 'package:shared/shared.dart';

/// How often the head-to-head jobs run. A round locks at its first kickoff,
/// so the tick bounds how late a lock can come. Outside those moments a run
/// is a handful of cheap reads, except the absence job, which reads every
/// group's sheet and so runs no more often than [h2hAbsenceEvery].
const Duration h2hLeagueTick = Duration(minutes: 5);

/// egr01a: the absence job runs once in each of these. Its swap window
/// (`H2hAbsencePolicy.relegationLead`) is an hour, so a run falls inside it.
const Duration h2hAbsenceEvery = Duration(minutes: 30);

/// Which [h2hAbsenceEvery] slot the absence job last succeeded in. A run that
/// failed leaves the slot due, so the next tick tries again.
final class H2hAbsenceGate {
  int? _done;

  int _slot(DateTime now) =>
      now.millisecondsSinceEpoch ~/ h2hAbsenceEvery.inMilliseconds;

  /// Whether the job has not yet succeeded in the slot of [now].
  bool due(DateTime now) => _done != _slot(now);

  /// Records a run that succeeded at [now].
  void done(DateTime now) => _done = _slot(now);
}

/// How long after boot the first run starts, so it never competes with the
/// startup probe or the first requests.
const Duration h2hLeagueFirstRunDelay = Duration(minutes: 3);

/// NK_H2O01: extra runs just after a Riyadh month opens, so the new month is
/// drawn before 00:02 instead of on whichever tick comes next. The later
/// ones cover a run skipped because another was still going.
const List<Duration> h2hMonthOpenRuns = [
  Duration(seconds: 2),
  Duration(seconds: 40),
  Duration(seconds: 80),
];

/// The first instant after [now] that lies [offset] past a Riyadh month start.
DateTime nextH2hMonthOpenRun(DateTime now, Duration offset) {
  const riyadh = Duration(hours: 3);
  final local = now.toUtc().add(riyadh);
  final at = DateTime.utc(local.year, local.month).subtract(riyadh).add(offset);
  return at.isAfter(now)
      ? at
      : DateTime.utc(local.year, local.month + 1).subtract(riyadh).add(offset);
}

/// Calls [run] at each of [h2hMonthOpenRuns], every month. [clock] and [once]
/// exist for tests.
void scheduleH2hMonthOpen(
  void Function() run, {
  DateTime Function() clock = DateTime.now,
  OneShotTimerFactory once = Timer.new,
}) {
  for (final offset in h2hMonthOpenRuns) {
    void arm(DateTime after) {
      final at = nextH2hMonthOpenRun(after, offset);
      once(at.difference(clock()), () {
        run();
        arm(at);
      });
    }

    arm(clock());
  }
}

/// Runs the monthly head-to-head league (migration 0100), four jobs in
/// order on each tick:
///
/// 1. `RunH2hRounds`: approves a regular day 24 hours before its first
///    kickoff when no admin did, and locks each round once its first match
///    has started.
/// 2. `RunH2hAbsence` (NK183, 0189): warns an elite player after a second
///    consecutive absence, and swaps the seats of those with three, an hour
///    before the next round. At most once in [h2hAbsenceEvery].
/// 3. `CloseH2hMonth`: judges a month once it has ended and its results are
///    in (a pilot month closes without a single event).
/// 4. `DrawH2hMonth`: draws the month once it opened, after the previous
///    month was judged.
///
/// Closing comes before drawing so a new month is drawn on the tick its
/// predecessor was judged. Each job is unit-tested in the application
/// package and is idempotent: a failed job is logged, reported, and simply
/// run again on the next tick, and it does not stop the jobs after it.
/// The scheduler never throws and never awaits, so it cannot take the
/// server down.
Timer startH2hLeagueScheduler(CompositionRoot root) {
  Timer(h2hLeagueFirstRunDelay, () {
    unawaited(_tick(root));
  });
  scheduleH2hMonthOpen(() => unawaited(_tick(root)));
  return phasedPeriodic(h2hLeaguePhase, h2hLeagueTick, (_) {
    unawaited(_tick(root));
  });
}

/// One run at a time: a tick that fires while the previous run is still
/// going is skipped, not stacked (see single_flight.dart).
final Future<void> Function(CompositionRoot) _tick = singleFlight(
  (root) => runH2hLeagueTick(
    root,
    now: DateTime.now().toUtc(),
    absence: _absenceGate,
  ),
);

/// The absence job's pace, kept for the life of the process.
final H2hAbsenceGate _absenceGate = H2hAbsenceGate();

/// One tick of the jobs above at [now]; [absence] paces the absence job.
Future<void> runH2hLeagueTick(
  CompositionRoot root, {
  required DateTime now,
  required H2hAbsenceGate absence,
}) async {
  await _job(root, 'h2h-rounds', () async {
    final result = await root.runH2hRounds(now: now);
    return switch (result) {
      Ok<H2hRoundsRun>(:final value) => Result<String?>.ok(
        value.approved + value.locked == 0
            ? null
            : 'approved ${value.approved}, locked ${value.locked}',
      ),
      Err<H2hRoundsRun>(:final error) => Result<String?>.err(error),
    };
  });
  // NK183: relegation for absence (0189), after the rounds so a round
  // approved this tick is the next round it swaps before.
  // egr01a: not on every tick (h2hAbsenceEvery).
  if (absence.due(now)) {
    await _job(root, 'h2h-absence', () async {
      final result = await root.runH2hAbsence(now: now);
      if (result is Ok<H2hAbsenceRun>) {
        absence.done(now);
      }
      return switch (result) {
        Ok<H2hAbsenceRun>(:final value) => Result<String?>.ok(
          value.warned + value.moved + value.unfilled == 0
              ? null
              : 'warned ${value.warned}, moved ${value.moved}, '
                    'no substitute ${value.unfilled}',
        ),
        Err<H2hAbsenceRun>(:final error) => Result<String?>.err(error),
      };
    });
  }
  // NK388_07: new players, and players back from absence, into a group
  // that plays (0229), after the absence swaps; a new group plays at once.
  await _job(root, 'h2h-newcomers', () async {
    final result = await root.seatH2hNewcomers(now: now);
    return switch (result) {
      Ok<H2hNewcomersRun>(:final value) => Result<String?>.ok(
        value.seated + value.opened == 0
            ? null
            : 'seated ${value.seated}, opened ${value.opened}',
      ),
      Err<H2hNewcomersRun>(:final error) => Result<String?>.err(error),
    };
  });
  // NK185: the Elite Cup (0190), after the rounds and the absence swaps:
  // it waits for the 19th round to be judged, then plays its stages on the
  // next qualifying days. Never blocks the month's close.
  await _job(root, 'h2h-cup', () async {
    final result = await root.runH2hCup(now: now);
    return switch (result) {
      Ok<H2hCupRun>(:final value) => Result<String?>.ok(
        value.entered +
                    value.scheduled +
                    value.locked +
                    value.decided +
                    value.crowned ==
                0
            ? null
            : 'entered ${value.entered}, scheduled ${value.scheduled}, '
                  'locked ${value.locked}, decided ${value.decided}, '
                  'crowned ${value.crowned}',
      ),
      Err<H2hCupRun>(:final error) => Result<String?>.err(error),
    };
  });
  await _job(root, 'h2h-close', () async {
    final result = await root.closeH2hMonth(now: now);
    return switch (result) {
      Ok<int>(:final value) => Result<String?>.ok(
        value == 0 ? null : 'closed $value month(s)',
      ),
      Err<int>(:final error) => Result<String?>.err(error),
    };
  });
  await _job(root, 'h2h-draw', () async {
    final result = await root.drawH2hMonth(now: now);
    return switch (result) {
      Ok<int>(:final value) => Result<String?>.ok(
        value == 0 ? null : 'seated $value',
      ),
      Err<int>(:final error) => Result<String?>.err(error),
    };
  });
}

/// Runs one job: prints its summary when it did something, and logs and
/// reports a failure or a throw without stopping the next job.
Future<void> _job(
  CompositionRoot root,
  String job,
  Future<Result<String?>> Function() run,
) async {
  try {
    final result = await run();
    switch (result) {
      case Ok<String?>(:final value):
        if (value != null) {
          // ignore: avoid_print
          print('$job: $value');
        }
      case Err<String?>(:final error):
        // ignore: avoid_print
        print('$job failed: ${error.code} ${error.message}');
        await reportJobFailure(root, job: job, error: error);
    }
  } on Object catch (error, stackTrace) {
    // ignore: avoid_print
    print('$job threw: $error');
    await reportJobFailure(
      root,
      job: job,
      error: error,
      stackTrace: stackTrace,
    );
  }
}
