/// Consent comes before the ads SDK (script 07a): the web build and other
/// platforms never ask, the message is shown only after the consent state is
/// read, and the SDK starts only where ads may be requested.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ads_consent.dart';
import 'package:mobile/core/ads/ads_diagnostics.dart';
import 'package:mobile/core/ads/consent_retry.dart';

void main() {
  group('gatherAdsConsent', () {
    test('the web build never asks', () async {
      final List<String> calls = <String>[];
      final bool allowed = await gatherAdsConsent(
        isWeb: true,
        platform: TargetPlatform.android,
        updateInfo: () async => calls.add('update'),
        showFormIfRequired: () async => calls.add('form'),
        canRequestAds: () async {
          calls.add('can');
          return true;
        },
      );
      expect(allowed, isFalse);
      expect(calls, isEmpty);
    });

    test('a platform other than Android never asks', () async {
      for (final TargetPlatform platform in <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      ]) {
        final List<String> calls = <String>[];
        final bool allowed = await gatherAdsConsent(
          isWeb: false,
          platform: platform,
          updateInfo: () async => calls.add('update'),
          showFormIfRequired: () async => calls.add('form'),
          canRequestAds: () async {
            calls.add('can');
            return true;
          },
        );
        expect(allowed, isFalse, reason: '$platform');
        expect(calls, isEmpty, reason: '$platform');
      }
    });

    test(
      'the state is read, then the message, then ads are asked about',
      () async {
        final List<String> calls = <String>[];
        final bool allowed = await gatherAdsConsent(
          isWeb: false,
          platform: TargetPlatform.android,
          updateInfo: () async => calls.add('update'),
          showFormIfRequired: () async => calls.add('form'),
          canRequestAds: () async {
            calls.add('can');
            return true;
          },
        );
        expect(allowed, isTrue);
        expect(calls, <String>['update', 'form', 'can']);
      },
    );

    test('a player who refuses gets no ads', () async {
      final bool allowed = await gatherAdsConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        updateInfo: () async {},
        showFormIfRequired: () async {},
        canRequestAds: () async => false,
      );
      expect(allowed, isFalse);
    });

    test('a state that did not update skips the message', () async {
      final List<String> calls = <String>[];
      final bool allowed = await gatherAdsConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        updateInfo: () async {
          calls.add('update');
          throw StateError('offline');
        },
        showFormIfRequired: () async => calls.add('form'),
        canRequestAds: () async {
          calls.add('can');
          return true;
        },
      );
      expect(calls, <String>['update', 'can']);
      expect(allowed, isTrue, reason: 'an earlier answer still decides');
    });

    test('a message that failed leaves the earlier answer in force', () async {
      final bool allowed = await gatherAdsConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        updateInfo: () async {},
        showFormIfRequired: () async => throw StateError('no form'),
        canRequestAds: () async => true,
      );
      expect(allowed, isTrue);
    });

    test('a check that fails means no ads and throws nothing', () async {
      final bool allowed = await gatherAdsConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        updateInfo: () async {},
        showFormIfRequired: () async {},
        canRequestAds: () async => throw StateError('plugin failed'),
      );
      expect(allowed, isFalse);
    });

    test('an error the plugin raises on its own never escapes', () async {
      await gatherAdsConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        updateInfo: () {
          unawaited(Future<void>.error(StateError('plugin failed')));
          return Future<void>.value();
        },
        showFormIfRequired: () async {},
        canRequestAds: () async => false,
      );
      await Future<void>.delayed(Duration.zero);
      // never escapes: an uncaught error would fail this test by itself.
    });
  });

  group('startAdsWithConsent', () {
    setUp(resetAdsStartForTest);

    test('the SDK starts after consent', () async {
      final List<String> calls = <String>[];
      final bool started = await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: () async {
          calls.add('gather');
          return true;
        },
        start: () async {
          calls.add('start');
          return true;
        },
      );
      expect(started, isTrue);
      expect(calls, <String>['gather', 'start']);
    });

    test('without consent the SDK never starts', () async {
      int starts = 0;
      final bool started = await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: () async => false,
        start: () async {
          starts++;
          return true;
        },
      );
      expect(started, isFalse);
      expect(starts, 0);
    });

    test('the web build neither asks nor starts', () async {
      final List<String> calls = <String>[];
      final bool started = await startAdsWithConsent(
        isWeb: true,
        platform: TargetPlatform.android,
        gather: () async {
          calls.add('gather');
          return true;
        },
        start: () async {
          calls.add('start');
          return true;
        },
      );
      expect(started, isFalse);
      expect(calls, isEmpty);
    });

    test('callers at the same time share one consent flow', () async {
      final Completer<bool> gate = Completer<bool>();
      int gathers = 0;
      int starts = 0;
      Future<bool> gather() {
        gathers++;
        return gate.future;
      }

      Future<bool> start() async {
        starts++;
        return true;
      }

      final Future<bool> first = startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: gather,
        start: start,
      );
      final Future<bool> second = startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: gather,
        start: start,
      );
      gate.complete(true);
      expect(await Future.wait<bool>(<Future<bool>>[first, second]), <bool>[
        true,
        true,
      ]);
      final bool third = await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: gather,
        start: start,
      );
      expect(third, isTrue);
      expect(gathers, 1);
      expect(starts, 1);
    });

    test('a refusal is not remembered: the next call asks again', () async {
      int gathers = 0;
      final bool first = await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: () async {
          gathers++;
          return false;
        },
        start: () async => true,
      );
      await Future<void>.delayed(Duration.zero);
      final bool second = await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: () async {
          gathers++;
          return true;
        },
        start: () async => true,
      );
      expect(first, isFalse);
      expect(second, isTrue);
      expect(gathers, 2);
    });

    test('a step that throws means no ads and throws nothing', () async {
      final bool started = await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: () async => throw StateError('plugin failed'),
        start: () async => true,
      );
      expect(started, isFalse);
    });
  });

  group('late consent refresh', () {
    setUp(resetAdsStartForTest);

    Future<bool> gatherLate({
      required Future<void> Function() updateInfo,
      required Future<bool> Function() canRequestAds,
      required Future<void> Function(Duration delay) wait,
      required void Function() onLateConsent,
      Future<void> Function()? showFormIfRequired,
      List<Object>? sent,
    }) {
      final List<Object> sink = sent ?? <Object>[];
      return gatherAdsConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        updateInfo: updateInfo,
        showFormIfRequired: showFormIfRequired ?? () async {},
        canRequestAds: canRequestAds,
        consentState: () async => 'required',
        diagnostics: AdsDiagnostics(
          sink: (Object failure, String where) => sink.add(failure),
        ),
        onLateConsent: onLateConsent,
        wait: wait,
      );
    }

    test('a refusal after a failed update tries again later', () async {
      final List<Duration> waits = <Duration>[];
      final List<String> calls = <String>[];
      int updates = 0;
      int lateCalls = 0;
      final bool first = await gatherLate(
        updateInfo: () async {
          updates++;
          calls.add('update $updates');
          if (updates == 1) throw StateError('The server timed out.');
        },
        showFormIfRequired: () async => calls.add('form'),
        canRequestAds: () async {
          calls.add('can');
          return updates > 1;
        },
        wait: (Duration delay) async => waits.add(delay),
        onLateConsent: () => lateCalls++,
      );
      expect(first, isFalse);
      await pumpEventQueue();
      expect(calls, <String>['update 1', 'can', 'update 2', 'form', 'can']);
      expect(waits, const <Duration>[Duration(seconds: 30)]);
      expect(lateCalls, 1);
    });

    test('the first answer does not wait for the retries', () async {
      final Completer<void> gate = Completer<void>();
      int lateCalls = 0;
      final bool first = await gatherLate(
        updateInfo: () async => throw StateError('timed out'),
        canRequestAds: () async => false,
        wait: (Duration delay) => gate.future,
        onLateConsent: () => lateCalls++,
      );
      expect(first, isFalse, reason: 'answered while the wait never ended');
      gate.complete();
      await pumpEventQueue();
      expect(lateCalls, 0);
    });

    test('an update that works at once is never retried', () async {
      final List<Duration> waits = <Duration>[];
      int updates = 0;
      int lateCalls = 0;
      final bool first = await gatherLate(
        updateInfo: () async {
          updates++;
        },
        canRequestAds: () async => true,
        wait: (Duration delay) async => waits.add(delay),
        onLateConsent: () => lateCalls++,
      );
      await pumpEventQueue();
      expect(first, isTrue);
      expect(updates, 1);
      expect(waits, isEmpty);
      expect(lateCalls, 0);
    });

    test('a failed update with ads already allowed is not retried', () async {
      final List<Duration> waits = <Duration>[];
      int updates = 0;
      int lateCalls = 0;
      final bool first = await gatherLate(
        updateInfo: () async {
          updates++;
          throw StateError('offline');
        },
        canRequestAds: () async => true,
        wait: (Duration delay) async => waits.add(delay),
        onLateConsent: () => lateCalls++,
      );
      await pumpEventQueue();
      expect(first, isTrue);
      expect(updates, 1);
      expect(waits, isEmpty);
      expect(lateCalls, 0);
    });

    test('six attempts at most, with the waits of the schedule', () async {
      final List<Duration> waits = <Duration>[];
      int updates = 0;
      int lateCalls = 0;
      await gatherLate(
        updateInfo: () async {
          updates++;
          throw StateError('timed out');
        },
        canRequestAds: () async => false,
        wait: (Duration delay) async => waits.add(delay),
        onLateConsent: () => lateCalls++,
      );
      await pumpEventQueue();
      expect(updates, 6);
      expect(waits, adsRetryDelays);
      expect(lateCalls, 0);
    });

    test('a late update that still gets a no starts nothing', () async {
      int updates = 0;
      int forms = 0;
      int lateCalls = 0;
      await gatherLate(
        updateInfo: () async {
          updates++;
          if (updates == 1) throw StateError('timed out');
        },
        showFormIfRequired: () async {
          forms++;
        },
        canRequestAds: () async => false,
        wait: (Duration delay) async {},
        onLateConsent: () => lateCalls++,
      );
      await pumpEventQueue();
      expect(updates, 2);
      expect(forms, 1);
      expect(lateCalls, 0);
    });

    test('a late message that fails is reported and ads still asked', () async {
      final List<Object> sent = <Object>[];
      int updates = 0;
      int lateCalls = 0;
      await gatherLate(
        updateInfo: () async {
          updates++;
          if (updates == 1) throw StateError('timed out');
        },
        showFormIfRequired: () async => throw StateError('no form'),
        canRequestAds: () async => updates > 1,
        wait: (Duration delay) async {},
        onLateConsent: () => lateCalls++,
        sent: sent,
      );
      await pumpEventQueue();
      expect(
        sent.map((Object e) => e.toString()),
        contains('consent-form: Bad state: no form'),
      );
      expect(lateCalls, 1);
    });

    test('a second call does not start a second loop', () async {
      final Completer<void> gate = Completer<void>();
      final List<Duration> waits = <Duration>[];
      int updates = 0;
      Future<bool> call() => gatherLate(
        updateInfo: () async {
          updates++;
          throw StateError('timed out');
        },
        canRequestAds: () async => false,
        wait: (Duration delay) {
          waits.add(delay);
          return gate.future;
        },
        onLateConsent: () {},
      );
      await call();
      await pumpEventQueue();
      await call();
      await pumpEventQueue();
      expect(waits.length, 1, reason: 'one loop, waiting at its first wait');
      expect(updates, 2, reason: 'one launch update per call, no retry yet');
      gate.complete();
      await pumpEventQueue();
    });
  });

  group('startAdsLate', () {
    setUp(resetAdsStartForTest);

    test('a late start answers later callers and tells the banner', () async {
      final int before = adsStartedLate.value;
      int gathers = 0;
      await startAdsLate(start: () async => true);
      expect(adsStartedLate.value, before + 1);
      final bool started = await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: () async {
          gathers++;
          return true;
        },
        start: () async => true,
      );
      expect(started, isTrue);
      expect(gathers, 0);
    });

    test('a start that did not happen changes nothing', () async {
      final int before = adsStartedLate.value;
      int gathers = 0;
      await startAdsLate(start: () async => false);
      expect(adsStartedLate.value, before);
      await startAdsWithConsent(
        isWeb: false,
        platform: TargetPlatform.android,
        gather: () async {
          gathers++;
          return false;
        },
        start: () async => true,
      );
      expect(gathers, 1);
    });

    test('a start that throws changes nothing and throws nothing', () async {
      final int before = adsStartedLate.value;
      await startAdsLate(start: () async => throw StateError('plugin failed'));
      expect(adsStartedLate.value, before);
    });
  });
}
