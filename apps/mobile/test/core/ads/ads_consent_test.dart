/// Consent comes before the ads SDK (script 07a): the web build and other
/// platforms never ask, the message is shown only after the consent state is
/// read, and the SDK starts only where ads may be requested.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ads_consent.dart';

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
}
