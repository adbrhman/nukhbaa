import 'dart:async';

import 'package:infrastructure/infrastructure.dart'
    show DbEgressTally, DbRequestTally;
import 'package:server/scheduler/badge_evaluation_scheduler.dart';
import 'package:server/scheduler/egress_scheduler.dart';
import 'package:server/scheduler/friend_duel_scheduler.dart';
import 'package:server/scheduler/group_duel_scheduler.dart';
import 'package:server/scheduler/h2h_league_scheduler.dart';
import 'package:server/scheduler/incomplete_day_scheduler.dart';
import 'package:server/scheduler/match_day_settlement_scheduler.dart';
import 'package:server/scheduler/month_crown_scheduler.dart';
import 'package:server/scheduler/monthly_season_scheduler.dart';
import 'package:server/scheduler/notification_queue_scheduler.dart';
import 'package:server/scheduler/phased_timer.dart';
import 'package:server/scheduler/pre_match_scheduler.dart';
import 'package:server/scheduler/provider_sync_scheduler.dart';
import 'package:server/scheduler/reminder_scheduler.dart';
import 'package:server/scheduler/rescore_scheduler.dart';
import 'package:server/scheduler/streak_saver_scheduler.dart';
import 'package:server/scheduler/week_crown_scheduler.dart';
import 'package:test/test.dart';

/// A timer that only records whether it was cancelled.
final class _FakeTimer implements Timer {
  bool cancelled = false;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;

  @override
  void cancel() => cancelled = true;
}

void main() {
  group('phasedPeriodic', () {
    late List<Duration> onceDurations;
    late List<void Function()> onceCallbacks;
    late List<Duration> periods;
    late List<void Function(Timer)> periodCallbacks;
    late List<_FakeTimer> made;

    Timer once(Duration d, void Function() cb) {
      onceDurations.add(d);
      onceCallbacks.add(cb);
      final t = _FakeTimer();
      made.add(t);
      return t;
    }

    Timer every(Duration d, void Function(Timer) cb) {
      periods.add(d);
      periodCallbacks.add(cb);
      final t = _FakeTimer();
      made.add(t);
      return t;
    }

    setUp(() {
      onceDurations = [];
      onceCallbacks = [];
      periods = [];
      periodCallbacks = [];
      made = [];
    });

    test('waits for the phase, then runs on the tick', () {
      var runs = 0;
      phasedPeriodic(
        const Duration(seconds: 12),
        const Duration(minutes: 10),
        (_) => runs++,
        once: once,
        every: every,
      );

      expect(onceDurations, [const Duration(seconds: 12)]);
      expect(periods, isEmpty, reason: 'no period before the phase');

      onceCallbacks.single();
      expect(periods, [const Duration(minutes: 10)]);
      expect(runs, 0, reason: 'the first run is one tick after the phase');

      periodCallbacks.single(made.last);
      periodCallbacks.single(made.last);
      expect(runs, 2);
    });

    test('cancelled during the phase, the period never starts', () {
      final timer = phasedPeriodic(
        const Duration(seconds: 4),
        const Duration(minutes: 5),
        (_) {},
        once: once,
        every: every,
      );

      timer.cancel();
      expect(made.single.cancelled, isTrue);
      onceCallbacks.single();
      expect(periods, isEmpty);
      expect(timer.isActive, isFalse);
    });

    test('cancelled after the phase, the period stops', () {
      final timer = phasedPeriodic(
        Duration.zero,
        const Duration(minutes: 2),
        (_) {},
        once: once,
        every: every,
      );
      onceCallbacks.single();

      timer.cancel();
      expect(made.last.cancelled, isTrue);
    });

    // NK_EGR02C_6
    group('egress report names (egr02c)', () {
      tearDown(() => DbRequestTally.egress = null);

      /// Runs one period of a job at [phase] and returns the tally it saw.
      DbRequestTally? seenBy(Duration phase) {
        DbRequestTally? seen = DbRequestTally();
        phasedPeriodic(
          phase,
          const Duration(minutes: 1),
          (_) => seen = DbRequestTally.current,
          once: once,
          every: every,
        );
        onceCallbacks.last();
        periodCallbacks.last(made.last);
        return seen;
      }

      test('a job runs under its own key while the tally is on', () {
        DbRequestTally.egress = DbEgressTally();

        expect(seenBy(h2hLeaguePhase)?.route, 'job h2h-league');
      });

      test('every scheduler has its own name', () {
        DbRequestTally.egress = DbEgressTally();
        final Map<Duration, String> names = <Duration, String>{
          providerLivePhase: 'provider-live',
          providerFixturesPhase: 'provider-fixtures',
          providerResultsPhase: 'provider-results',
          matchDetailsPhase: 'match-details',
          notificationQueuePhase: 'notification-queue',
          h2hLeaguePhase: 'h2h-league',
          reminderPhase: 'reminder',
          preMatchPhase: 'pre-match',
          streakSaverPhase: 'streak-saver',
          incompleteDayPhase: 'incomplete-day',
          badgeEvaluationPhase: 'badge-evaluation',
          rescorePhase: 'rescore',
          supportImagePhase: 'support-image',
          cacheEpochPhase: 'cache-epoch',
          matchDaySettlementPhase: 'match-day-settlement',
          monthlySeasonPhase: 'monthly-season',
          monthCrownPhase: 'month-crown',
          weekCrownPhase: 'week-crown',
          friendDuelPhase: 'friend-duel',
          groupDuelPhase: 'group-duels',
        };

        for (final MapEntry<Duration, String> job in names.entries) {
          expect(
            seenBy(job.key)?.route,
            'job ${job.value}',
            reason: 'phase ${job.key}',
          );
        }
      });

      test('the key follows the job across awaits', () async {
        DbRequestTally.egress = DbEgressTally();
        final Completer<void> done = Completer<void>();
        String? seen;
        phasedPeriodic(
          h2hLeaguePhase,
          h2hLeagueTick,
          (_) {
            unawaited(() async {
              await Future<void>.delayed(Duration.zero);
              seen = DbRequestTally.current?.route;
              done.complete();
            }());
          },
          once: once,
          every: every,
        );
        onceCallbacks.single();

        periodCallbacks.single(made.last);
        await done.future;

        expect(seen, 'job h2h-league');
      });

      test('off, a job runs outside any request tally', () {
        expect(DbRequestTally.egress, isNull);

        expect(seenBy(h2hLeaguePhase), isNull);
      });

      test('a phase with no name runs outside any tally too', () {
        DbRequestTally.egress = DbEgressTally();

        expect(seenBy(egressLogPhase), isNull);
        expect(seenBy(const Duration(seconds: 59)), isNull);
      });
    });
  });

  test('no two schedulers ever fire in the same second', () {
    // Every scheduler's (phase, tick). Two jobs meet only when their phases
    // differ by a multiple of the greatest common divisor of their ticks.
    final jobs = <String, (Duration, Duration)>{
      'provider live': (providerLivePhase, providerLiveTick),
      'provider fixtures': (providerFixturesPhase, providerFixturesTick),
      'provider results': (providerResultsPhase, providerResultsTick),
      'notification queue': (notificationQueuePhase, notificationQueueTick),
      'h2h league': (h2hLeaguePhase, h2hLeagueTick),
      'reminder': (reminderPhase, reminderTick),
      'pre-match': (preMatchPhase, preMatchTick),
      'streak saver': (streakSaverPhase, streakSaverTick),
      'incomplete day': (incompleteDayPhase, incompleteDayTick),
      'badge evaluation': (badgeEvaluationPhase, badgeEvaluationTick),
      'rescore': (rescorePhase, rescoreTick),
      'match-day settlement': (matchDaySettlementPhase, matchDaySettlementTick),
      'monthly season': (monthlySeasonPhase, monthlySeasonTick),
      'match details': (matchDetailsPhase, matchDetailsTick),
      'month crown': (monthCrownPhase, monthCrownTick),
      'week crown': (weekCrownPhase, weekCrownTick),
      'friend duels': (friendDuelPhase, friendDuelTick),
      'group duels': (groupDuelPhase, groupDuelTick),
      'egress log': (egressLogPhase, egressLogTick),
    };
    int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
    final names = jobs.keys.toList();
    for (var i = 0; i < names.length; i++) {
      for (var j = i + 1; j < names.length; j++) {
        final (pa, ta) = jobs[names[i]]!;
        final (pb, tb) = jobs[names[j]]!;
        final g = gcd(ta.inSeconds, tb.inSeconds);
        final diff = (pa.inSeconds - pb.inSeconds).abs();
        expect(
          diff % g,
          isNot(0),
          reason: '${names[i]} and ${names[j]} fire together',
        );
      }
    }
  });
}
