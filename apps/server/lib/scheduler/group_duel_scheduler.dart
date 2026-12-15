import 'dart:async';

import 'package:application/application.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/scheduler/job_failure.dart';
import 'package:server/scheduler/phased_timer.dart';
import 'package:server/scheduler/single_flight.dart';
import 'package:shared/shared.dart';

// NKsqd08e
/// How often the daily duels of the groups are looked at. With no duels
/// group a look costs one small read.
const Duration groupDuelTick = Duration(minutes: 30);

/// How long after boot the first look runs, clear of the startup probe and
/// the other schedulers' first runs.
const Duration groupDuelFirstRunDelay = Duration(minutes: 7);

/// Settles the ready days of every `duels` group (see `SettleGroupDuels`,
/// sqd08e). Runs beside the friend duel rooms' own scheduler: the daily
/// duels of a group are the group's, not the rooms', and they have a switch
/// of their own: `SettleGroupDuels` reads the owners' `group_duels` switch on
/// every run (off until the owner turns it on), so a look while it is off
/// reads nothing.
///
/// In-process like every other schedule here: never throws and never awaits,
/// a failed run is logged and retried on the next tick, and single_flight
/// keeps a slow run from being joined by the next one.
Timer startGroupDuelScheduler(CompositionRoot root) {
  Timer(groupDuelFirstRunDelay, () {
    unawaited(_look(root));
  });
  return phasedPeriodic(groupDuelPhase, groupDuelTick, (_) {
    unawaited(_look(root));
  });
}

final Future<void> Function(CompositionRoot) _look = singleFlight(
  lookAtGroupDuels,
);

/// One look at the groups. Public so that a test runs it without timers.
Future<void> lookAtGroupDuels(CompositionRoot root) async {
  final settle = root.settleGroupDuels;
  if (settle == null) {
    return;
  }
  try {
    final result = await settle(now: DateTime.now().toUtc());
    switch (result) {
      case Ok<GroupDuelSettleRun>(:final value):
        if (value.daysWritten > 0) {
          // ignore: avoid_print
          print(
            'group duels: ${value.daysWritten} day(s) written of '
            '${value.groups} group(s)',
          );
        }
        for (final failure in value.failures.entries) {
          // ignore: avoid_print
          print(
            'group duels: group ${failure.key.value} failed: '
            '${failure.value.code} ${failure.value.message}',
          );
          await reportJobFailure(
            root,
            job: 'group-duels',
            error: failure.value,
          );
        }
      case Err<GroupDuelSettleRun>(:final error):
        // ignore: avoid_print
        print('group duels failed: ${error.code} ${error.message}');
        await reportJobFailure(root, job: 'group-duels', error: error);
    }
  } on Object catch (error, stackTrace) {
    // ignore: avoid_print
    print('group duels threw: $error');
    await reportJobFailure(
      root,
      job: 'group-duels',
      error: error,
      stackTrace: stackTrace,
    );
  }
}
