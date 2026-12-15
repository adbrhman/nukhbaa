/// Keeps the in-process schedulers from firing in the same second.
library;

import 'dart:async';

import 'package:infrastructure/infrastructure.dart' show DbRequestTally;

/// Every scheduler used to start its `Timer.periodic` at boot, all within the
/// same millisecond. A 5, 10, 15 and 30 minute tick then meet at every
/// half hour: on 2026-10-16 at 12:19:38 five jobs (h2h, badges, rescore,
/// referrals, overtaken) asked for a connection in the same second, beside
/// the players' requests, on a server with 0.2 vCPU. Each job now starts its
/// period after a phase of its own, below a minute. Every tick is a whole
/// number of minutes, so two phases that differ by less than a minute never
/// meet again (audit NUKHBA-007b, script 99). The weekly league was deleted
/// on 2026-10-18 (script 114), with its closure and overtaken jobs, and
/// the invitations on 2026-10-26, with their qualification job.
const Duration providerLivePhase = Duration.zero;

/// See [providerLivePhase].
const Duration providerFixturesPhase = Duration(seconds: 2);

/// See [providerLivePhase].
const Duration notificationQueuePhase = Duration(seconds: 4);

/// See [providerLivePhase].
const Duration h2hLeaguePhase = Duration(seconds: 8);

/// See [providerLivePhase].
const Duration reminderPhase = Duration(seconds: 12);

/// See [providerLivePhase].
const Duration preMatchPhase = Duration(seconds: 16);

/// See [providerLivePhase].
const Duration streakSaverPhase = Duration(seconds: 20);

/// See [providerLivePhase].
const Duration incompleteDayPhase = Duration(seconds: 24);

/// See [providerLivePhase].
const Duration providerResultsPhase = Duration(seconds: 28);

/// See [providerLivePhase].
const Duration badgeEvaluationPhase = Duration(seconds: 32);

/// See [providerLivePhase].
const Duration rescorePhase = Duration(seconds: 36);

/// See [providerLivePhase].
const Duration supportImagePhase = Duration(seconds: 40);

/// See [providerLivePhase].
const Duration cacheEpochPhase = Duration(seconds: 44);

/// See [providerLivePhase].
const Duration matchDaySettlementPhase = Duration(seconds: 48);

/// See [providerLivePhase].
const Duration matchDetailsPhase = Duration(seconds: 52);

/// See [providerLivePhase].
const Duration monthlySeasonPhase = Duration(seconds: 56);

/// See [providerLivePhase]. The month's own crowning (script 204).
const Duration monthCrownPhase = Duration(seconds: 6);

/// See [providerLivePhase]. The week's own crowning (script 416).
const Duration weekCrownPhase = Duration(seconds: 10);

/// See [providerLivePhase]. The friend duel rooms (fdl13b4).
const Duration friendDuelPhase = Duration(seconds: 14);

/// See [providerLivePhase]. The daily duels of the groups
/// (sqd08e).
const Duration groupDuelPhase = Duration(seconds: 22);

// NK_EGR02C_1
/// See [providerLivePhase]. The egress report (egr02c).
const Duration egressLogPhase = Duration(seconds: 18);

// NK_EGR02C_2
/// The name each in-process job is filed under in the egress report
/// (egr02c), by the [phasedPeriodic] phase it starts at, in milliseconds.
/// No two jobs share a phase (the scheduler test checks it), so a phase is
/// a name. A job whose phase is not here is filed under `(no-request)`.
final Map<int, String> _jobNames = <int, String>{
  providerLivePhase.inMilliseconds: 'provider-live',
  providerFixturesPhase.inMilliseconds: 'provider-fixtures',
  notificationQueuePhase.inMilliseconds: 'notification-queue',
  h2hLeaguePhase.inMilliseconds: 'h2h-league',
  reminderPhase.inMilliseconds: 'reminder',
  preMatchPhase.inMilliseconds: 'pre-match',
  streakSaverPhase.inMilliseconds: 'streak-saver',
  incompleteDayPhase.inMilliseconds: 'incomplete-day',
  providerResultsPhase.inMilliseconds: 'provider-results',
  badgeEvaluationPhase.inMilliseconds: 'badge-evaluation',
  rescorePhase.inMilliseconds: 'rescore',
  supportImagePhase.inMilliseconds: 'support-image',
  cacheEpochPhase.inMilliseconds: 'cache-epoch',
  matchDaySettlementPhase.inMilliseconds: 'match-day-settlement',
  matchDetailsPhase.inMilliseconds: 'match-details',
  monthlySeasonPhase.inMilliseconds: 'monthly-season',
  monthCrownPhase.inMilliseconds: 'month-crown',
  weekCrownPhase.inMilliseconds: 'week-crown',
  friendDuelPhase.inMilliseconds: 'friend-duel',
  groupDuelPhase.inMilliseconds: 'group-duels',
};

/// Makes a one-shot timer; [Timer.new] in production.
typedef OneShotTimerFactory =
    Timer Function(Duration duration, void Function() callback);

/// Makes a periodic timer; [Timer.periodic] in production.
typedef PeriodicTimerFactory =
    Timer Function(Duration period, void Function(Timer timer) callback);

/// Calls [run] every [tick], the first time at [phase] + [tick].
///
/// The returned timer cancels both the wait for [phase] and the period.
/// While the egress report is on (`DbRequestTally.egress`, egr02c) every run
/// of a job whose phase is named above reads its statements under the key
/// `job <name>`; off, [run] is called as it always was.
///
/// [once] and [every] exist for tests.
Timer phasedPeriodic(
  Duration phase,
  Duration tick,
  void Function(Timer timer) run, {
  OneShotTimerFactory once = Timer.new,
  PeriodicTimerFactory every = Timer.periodic,
}) {
  final PhasedTimer timer = PhasedTimer._();
  // NK_EGR02C_3
  final String? job = _jobNames[phase.inMilliseconds];
  timer._wait = once(phase, () {
    if (timer._cancelled) {
      return;
    }
    timer._period = every(
      tick,
      job == null ? run : (Timer fired) => _runAs(job, () => run(fired)),
    );
  });
  return timer;
}

// NK_EGR02C_4
/// Runs [body] as the job [job]: while the egress report is on, the
/// statements it starts, awaited or not, are filed under `job <name>`
/// instead of `(no-request)`. Off, it is [body] and nothing else.
void _runAs(String job, void Function() body) {
  if (DbRequestTally.egress == null) {
    body();
    return;
  }
  DbRequestTally(route: 'job $job').run(body);
}

/// The timer [phasedPeriodic] returns.
final class PhasedTimer implements Timer {
  PhasedTimer._();

  Timer? _wait;
  Timer? _period;
  bool _cancelled = false;

  @override
  bool get isActive => !_cancelled;

  @override
  int get tick => _period?.tick ?? 0;

  @override
  void cancel() {
    _cancelled = true;
    _wait?.cancel();
    _period?.cancel();
  }
}
