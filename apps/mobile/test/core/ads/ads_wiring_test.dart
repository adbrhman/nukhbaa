/// Each step of the ad chain tells its diagnostics when it fails, and says
/// nothing when it works (script adf02c): the SDK start, the consent state,
/// the consent message, the permission check, and the banner slot's wiring.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ad_banner_slot.dart';
import 'package:mobile/core/ads/ads_bootstrap.dart';
import 'package:mobile/core/ads/ads_consent.dart';
import 'package:mobile/core/ads/ads_diagnostics.dart';

final class _Sent {
  final List<Object> failures = <Object>[];
  final List<String> wheres = <String>[];

  void call(Object failure, String where) {
    failures.add(failure);
    wheres.add(where);
  }

  List<String> get texts =>
      failures.map((Object failure) => failure.toString()).toList();
}

// The reports are sent without the chain waiting for them: let them land.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 10));

Future<bool> _gather(
  _Sent sent, {
  Future<void> Function()? updateInfo,
  Future<void> Function()? showFormIfRequired,
  Future<bool> Function()? canRequestAds,
  Future<String?> Function()? consentState,
  AdsDiagnostics? diagnostics,
}) async {
  final bool allowed = await gatherAdsConsent(
    isWeb: false,
    platform: TargetPlatform.android,
    updateInfo: updateInfo ?? () async {},
    showFormIfRequired: showFormIfRequired ?? () async {},
    canRequestAds: canRequestAds ?? () async => true,
    consentState: consentState ?? () async => 'required',
    diagnostics: diagnostics ?? AdsDiagnostics(sink: sent.call),
  );
  await _settle();
  return allowed;
}

void main() {
  group('startAdsSdk', () {
    test('a start that fails is reported as sdk-start', () async {
      final _Sent sent = _Sent();
      final bool started = await startAdsSdk(
        isWeb: false,
        platform: TargetPlatform.android,
        initialize: () async => throw StateError('boom'),
        diagnostics: AdsDiagnostics(sink: sent.call),
      );
      expect(started, isFalse);
      expect(sent.failures.single, isA<AdsSdkStartFailure>());
      expect(sent.texts.single, 'sdk-start: Bad state: boom');
      expect(sent.wheres.single, 'ads sdk-start');
    });

    test('a start that works reports nothing', () async {
      final _Sent sent = _Sent();
      final bool started = await startAdsSdk(
        isWeb: false,
        platform: TargetPlatform.android,
        initialize: () async => null,
        diagnostics: AdsDiagnostics(sink: sent.call),
      );
      expect(started, isTrue);
      expect(sent.failures, isEmpty);
    });

    test('the web build reports nothing: there is nothing to start', () async {
      final _Sent sent = _Sent();
      await startAdsSdk(
        isWeb: true,
        platform: TargetPlatform.android,
        initialize: () async => throw StateError('never called'),
        diagnostics: AdsDiagnostics(sink: sent.call),
      );
      expect(sent.failures, isEmpty);
    });

    test('an error the plugin raises on its own is reported too', () async {
      final _Sent sent = _Sent();
      final bool started = await startAdsSdk(
        isWeb: false,
        platform: TargetPlatform.android,
        initialize: () {
          unawaited(Future<void>.error(StateError('plugin failed')));
          return Future<Object?>.value();
        },
        diagnostics: AdsDiagnostics(sink: sent.call),
      );
      await _settle();
      // The plugin's own error reaches the zone's handler before the awaited
      // call returns, and that handler answers false: a start that raised
      // an error counts as not started (as before this script).
      expect(started, isFalse);
      expect(sent.texts, <String>[
        'sdk-start: uncaught: Bad state: plugin failed',
      ]);
    });
  });

  group('gatherAdsConsent', () {
    test('a consent state that did not update is reported', () async {
      final _Sent sent = _Sent();
      final bool allowed = await _gather(
        sent,
        updateInfo: () async => throw StateError('offline'),
        consentState: () async => 'unknown',
      );
      expect(allowed, isTrue, reason: 'an earlier answer still decides');
      expect(sent.texts, <String>['consent-update: Bad state: offline']);
      expect(sent.wheres, <String>['ads consent-update; consent: unknown']);
    });

    test('a message that failed is reported', () async {
      final _Sent sent = _Sent();
      final bool allowed = await _gather(
        sent,
        showFormIfRequired: () async => throw StateError('no form'),
      );
      expect(allowed, isTrue);
      expect(sent.texts, <String>['consent-form: Bad state: no form']);
      expect(sent.wheres, <String>['ads consent-form; consent: required']);
    });

    test('a check that fails is reported', () async {
      final _Sent sent = _Sent();
      final bool allowed = await _gather(
        sent,
        canRequestAds: () async => throw StateError('plugin failed'),
      );
      expect(allowed, isFalse);
      expect(sent.texts, <String>['consent-check: Bad state: plugin failed']);
    });

    test('a no from the check is reported as consent-refused', () async {
      final _Sent sent = _Sent();
      final bool allowed = await _gather(
        sent,
        canRequestAds: () async => false,
        consentState: () async => 'required',
      );
      expect(allowed, isFalse);
      expect(sent.texts, <String>['consent-refused: after a fresh state']);
      expect(sent.wheres, <String>['ads consent-refused; consent: required']);
    });

    test('a no after a failed update says so, beside the update', () async {
      final _Sent sent = _Sent();
      final bool allowed = await _gather(
        sent,
        updateInfo: () async => throw StateError('offline'),
        canRequestAds: () async => false,
      );
      expect(allowed, isFalse);
      expect(
        sent.texts,
        unorderedEquals(<String>[
          'consent-update: Bad state: offline',
          'consent-refused: after a failed update',
        ]),
      );
    });

    test('a chain that works reports nothing', () async {
      final _Sent sent = _Sent();
      final bool allowed = await _gather(sent);
      expect(allowed, isTrue);
      expect(sent.failures, isEmpty);
    });

    test('the web build reports nothing', () async {
      final _Sent sent = _Sent();
      final bool allowed = await gatherAdsConsent(
        isWeb: true,
        platform: TargetPlatform.android,
        updateInfo: () async => throw StateError('never called'),
        diagnostics: AdsDiagnostics(sink: sent.call),
      );
      await _settle();
      expect(allowed, isFalse);
      expect(sent.failures, isEmpty);
    });

    test('a state that cannot be read is sent without it', () async {
      final _Sent sent = _Sent();
      await _gather(
        sent,
        updateInfo: () async => throw StateError('offline'),
        consentState: () async => throw StateError('no plugin'),
      );
      expect(sent.wheres, <String>['ads consent-update']);
    });

    test('one run reports a step once, however many times it asks', () async {
      final _Sent sent = _Sent();
      final AdsDiagnostics diagnostics = AdsDiagnostics(sink: sent.call);
      for (int i = 0; i < 3; i++) {
        await _gather(
          sent,
          canRequestAds: () async => false,
          diagnostics: diagnostics,
        );
      }
      expect(sent.failures.length, 1);
    });
  });

  group('AdBannerSlot', () {
    testWidgets('a slot whose SDK did not start reports nothing', (
      WidgetTester tester,
    ) async {
      final _Sent sent = _Sent();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.rtl,
          child: AdBannerSlot(
            start: () async => false,
            diagnostics: AdsDiagnostics(sink: sent.call),
          ),
        ),
      );
      await tester.pump();
      expect(sent.failures, isEmpty);
    });
  });
}
