import 'dart:async';

import 'package:application/application.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/scheduler/job_failure.dart';
import 'package:server/scheduler/phased_timer.dart';
import 'package:server/scheduler/single_flight.dart';
import 'package:shared/shared.dart';

/// How often the friend duel rooms are looked at. With no room running a
/// look costs one small read.
const Duration friendDuelTick = Duration(minutes: 30);

/// How long after boot the first look runs, clear of the startup probe and
/// the other schedulers' first runs.
const Duration friendDuelFirstRunDelay = Duration(minutes: 6);

/// Moves the friend duel rooms to their final and their champion (see
/// `AdvanceFriendDuels`).
///
/// In-process like every other schedule here: never throws and never awaits,
/// a failed run is logged and retried on the next tick, and single_flight
/// keeps a slow run from being joined by the next one.
Timer startFriendDuelScheduler(CompositionRoot root) {
  Timer(friendDuelFirstRunDelay, () {
    unawaited(_look(root));
  });
  return phasedPeriodic(friendDuelPhase, friendDuelTick, (_) {
    unawaited(_look(root));
  });
}

final Future<void> Function(CompositionRoot) _look = singleFlight(
  lookAtFriendDuels,
);

/// One look at the rooms. Public so that a test runs it without timers.
Future<void> lookAtFriendDuels(CompositionRoot root) async {
  final advance = root.advanceFriendDuels;
  if (advance == null) {
    return;
  }
  try {
    final result = await advance();
    switch (result) {
      case Ok<FriendDuelAdvanceRun>(:final value):
        if (value.finalsStarted > 0 || value.finished > 0) {
          // ignore: avoid_print
          print(
            'friend duels: ${value.finalsStarted} final(s) started, '
            '${value.finished} room(s) finished',
          );
        }
        for (final failure in value.failures.entries) {
          // ignore: avoid_print
          print(
            'friend duels: room ${failure.key.value} failed: '
            '${failure.value.code} ${failure.value.message}',
          );
          await reportJobFailure(
            root,
            job: 'friend-duels',
            error: failure.value,
          );
        }
      case Err<FriendDuelAdvanceRun>(:final error):
        // ignore: avoid_print
        print('friend duels failed: ${error.code} ${error.message}');
        await reportJobFailure(root, job: 'friend-duels', error: error);
    }
  } on Object catch (error, stackTrace) {
    // ignore: avoid_print
    print('friend duels threw: $error');
    await reportJobFailure(
      root,
      job: 'friend-duels',
      error: error,
      stackTrace: stackTrace,
    );
  }
}
