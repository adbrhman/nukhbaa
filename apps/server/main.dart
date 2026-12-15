import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/scheduler/badge_evaluation_scheduler.dart';
import 'package:server/scheduler/cache_epoch_scheduler.dart';
import 'package:server/scheduler/egress_scheduler.dart';
import 'package:server/scheduler/friend_duel_scheduler.dart';
import 'package:server/scheduler/group_duel_scheduler.dart';
import 'package:server/scheduler/h2h_league_scheduler.dart';
import 'package:server/scheduler/incomplete_day_scheduler.dart';
import 'package:server/scheduler/loop_lag_probe.dart';
import 'package:server/scheduler/match_day_settlement_scheduler.dart';
import 'package:server/scheduler/month_crown_scheduler.dart';
import 'package:server/scheduler/monthly_season_scheduler.dart';
import 'package:server/scheduler/notification_queue_scheduler.dart';
import 'package:server/scheduler/pre_match_scheduler.dart';
import 'package:server/scheduler/provider_sync_scheduler.dart';
import 'package:server/scheduler/reminder_scheduler.dart';
import 'package:server/scheduler/rescore_scheduler.dart';
import 'package:server/scheduler/scheduler_switch.dart';
import 'package:server/scheduler/single_flight.dart';
import 'package:server/scheduler/streak_saver_scheduler.dart';
import 'package:server/scheduler/support_image_scheduler.dart';
import 'package:server/scheduler/week_crown_scheduler.dart';

/// Fail-fast startup (matches [CompositionRoot.bootstrap]'s documented
/// intent): build the process-wide composition root — opening the Postgres
/// connection and validating Supabase auth config — BEFORE accepting any
/// request, so a misconfiguration surfaces immediately in the boot log, not
/// as a 500 on whichever request happens to arrive first.
Future<HttpServer> run(Handler handler, InternetAddress ip, int port) async {
  // NK_EGR02C_5
  // With NUKHBA_DB_EGRESS_LOG=1 the process adds up what every statement
  // reads, by request or job and statement, and prints the 12 largest
  // every 30 minutes (egr02c). Anything else leaves it off: nothing is
  // sized and nothing is printed. It starts before the composition root
  // so the reads of the boot are counted, and it runs with the schedulers
  // off too.
  startEgressScheduler(Platform.environment);

  final root = await CompositionRoot.instance();

  // Reads the cache epoch every minute and drops the read caches when a
  // write made outside this server moved it (migration 0194). Read
  // only, so it runs with the schedulers off too.
  startCacheEpochScheduler(root);

  // NK_PERF_02
  // Prints a line when this process's event loop is late by
  // NUKHBA_LOOP_LAG_MS or more (1000 by default, 0 turns it off). One loop
  // serves the requests and every scheduler below, and nothing measured
  // whether it stalls (perf02). It runs with the schedulers off too.
  startLoopLagProbe(Platform.environment);

  // In-process schedulers are ON by default. NUKHBA_SCHEDULERS=off skips
  // all of them: a local server on a shared database must not race the
  // deployed one (see scheduler_switch.dart).
  if (schedulersEnabled(Platform.environment)) {
    // The prediction reminder runs on a timer inside this process (see
    // reminder_scheduler.dart for why not pg_cron).
    startReminderScheduler(root);
    // Pushes the followers of a team whose match starts soon (see
    // pre_match_scheduler.dart).
    startPreMatchScheduler(root);
    // Warns a player whose run breaks at the next kickoff (see
    // streak_saver_scheduler.dart).
    startStreakSaverScheduler(root);
    // Tells a player who predicted part of the day how many matches are
    // still open (see incomplete_day_scheduler.dart).
    startIncompleteDayScheduler(root);
    // The weekly league was retired on 2026-10-18 (script 113): its weekly
    // closure and its "overtaken" pushes no longer run. The head-to-head
    // league below replaced it.
    // Delivers the pushes deferred out of quiet hours (see
    // notification_queue_scheduler.dart).
    startNotificationQueueScheduler(root);
    // Keeps the next monthly contest in place without an admin (see
    // monthly_season_scheduler.dart).
    startMonthlySeasonScheduler(root);
    // Moves the support pictures still kept in the database to
    // Storage, 20 every 10 minutes (see support_image_scheduler.dart).
    startSupportImageScheduler(root);
    startMatchDaySettlementScheduler(root);
    // Finishes the scoring of results whose scoring failed after they
    // were recorded (see rescore_scheduler.dart).
    startRescoreScheduler(root);
    // Crowns each month by itself once its last match is over, and tells
    // the owner (see month_crown_scheduler.dart, script 204).
    startMonthCrownScheduler(root);
    // Crowns each week by itself once its last match is over, and tells
    // the owner (see week_crown_scheduler.dart, script 416).
    startWeekCrownScheduler(root);
    // Approves and locks the head-to-head rounds, judges each month and
    // draws the next (see h2h_league_scheduler.dart).
    startH2hLeagueScheduler(root);
    // Moves the friend duel rooms to their final and champion (see
    // friend_duel_scheduler.dart).
    startFriendDuelScheduler(root);
    // Settles the ready days of every duels group (see
    // group_duel_scheduler.dart).
    startGroupDuelScheduler(root);
    // Awards the badges players have earned (see
    // badge_evaluation_scheduler.dart).
    startBadgeEvaluationScheduler(root);
    // Automatic fixtures/results (off unless configured; see
    // provider_sync_scheduler.dart).
    startProviderSyncScheduler(root);
  } else {
    // ignore: avoid_print
    print('schedulers: disabled by $schedulersEnvKey=off');
  }

  final server = await serve(handler, ip, port);
  _stopOnSigterm(server, root);
  return server;
}

/// Stops cleanly when the platform stops the container (audit M-28).
///
/// A redeploy sends SIGTERM and kills the process a while later. The server
/// now stops taking connections, lets the requests and sweeps in progress
/// finish (20 seconds at most), closes the database pool and exits, instead
/// of being cut wherever it was.
void _stopOnSigterm(HttpServer server, CompositionRoot root) {
  var stopping = false;
  ProcessSignal.sigterm.watch().listen((_) async {
    if (stopping) {
      return;
    }
    stopping = true;
    // ignore: avoid_print
    print('SIGTERM: finishing requests and sweeps, then stopping');
    try {
      await Future.wait<void>(<Future<void>>[
        server.close(),
        drainSweeps(),
      ]).timeout(const Duration(seconds: 20), onTimeout: () => const <void>[]);
      await root.dispose();
    } on Object {
      // Stopping anyway: the platform kills the process soon after.
    }
    exit(0);
  });
}
