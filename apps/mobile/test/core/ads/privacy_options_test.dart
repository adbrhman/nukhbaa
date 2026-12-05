/// The privacy options entry point (script 07b): the web build and other
/// platforms never ask the SDK, only a "required" answer asks for the entry,
/// and a failure hides it instead of reaching the player.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:mobile/core/ads/privacy_options.dart';

void main() {
  group('privacyOptionsRequired', () {
    test('the web build never asks the SDK', () async {
      final List<String> calls = <String>[];
      final bool needed = await privacyOptionsRequired(
        isWeb: true,
        platform: TargetPlatform.android,
        status: () async {
          calls.add('status');
          return PrivacyOptionsRequirementStatus.required;
        },
      );
      expect(needed, isFalse);
      expect(calls, isEmpty);
    });

    test('a platform other than Android never asks the SDK', () async {
      for (final TargetPlatform platform in <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      ]) {
        final List<String> calls = <String>[];
        final bool needed = await privacyOptionsRequired(
          isWeb: false,
          platform: platform,
          status: () async {
            calls.add('status');
            return PrivacyOptionsRequirementStatus.required;
          },
        );
        expect(needed, isFalse, reason: '$platform');
        expect(calls, isEmpty, reason: '$platform');
      }
    });

    test('only "required" asks for the entry', () async {
      final Map<PrivacyOptionsRequirementStatus, bool> expected =
          <PrivacyOptionsRequirementStatus, bool>{
            PrivacyOptionsRequirementStatus.required: true,
            PrivacyOptionsRequirementStatus.notRequired: false,
            PrivacyOptionsRequirementStatus.unknown: false,
          };
      for (final MapEntry<PrivacyOptionsRequirementStatus, bool> entry
          in expected.entries) {
        final bool needed = await privacyOptionsRequired(
          isWeb: false,
          platform: TargetPlatform.android,
          status: () async => entry.key,
        );
        expect(needed, entry.value, reason: '${entry.key}');
      }
    });

    test('a failing SDK call hides the entry and throws nothing', () async {
      final bool needed = await privacyOptionsRequired(
        isWeb: false,
        platform: TargetPlatform.android,
        status: () async => throw StateError('no plugin'),
      );
      expect(needed, isFalse);
    });
  });

  group('showPrivacyOptions', () {
    test('the web build never opens the form', () async {
      final List<String> calls = <String>[];
      final bool opened = await showPrivacyOptions(
        isWeb: true,
        platform: TargetPlatform.android,
        show: () async => calls.add('show'),
      );
      expect(opened, isFalse);
      expect(calls, isEmpty);
    });

    test('on Android the form opens once and the answer is true', () async {
      final List<String> calls = <String>[];
      final bool opened = await showPrivacyOptions(
        isWeb: false,
        platform: TargetPlatform.android,
        show: () async => calls.add('show'),
      );
      expect(opened, isTrue);
      expect(calls, <String>['show']);
    });

    test(
      'a form that fails to open answers false and throws nothing',
      () async {
        final bool opened = await showPrivacyOptions(
          isWeb: false,
          platform: TargetPlatform.android,
          show: () async => throw StateError('form error'),
        );
        expect(opened, isFalse);
      },
    );
  });
}
