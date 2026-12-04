/// The ads SDK starts on Android only, never on the web, and a failed start
/// never reaches the caller.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ads_bootstrap.dart';

void main() {
  test('Android starts the SDK once', () async {
    int starts = 0;
    final bool started = await startAdsSdk(
      isWeb: false,
      platform: TargetPlatform.android,
      initialize: () async {
        starts++;
        return null;
      },
    );
    expect(started, isTrue);
    expect(starts, 1);
  });

  test('the web build never starts the SDK', () async {
    int starts = 0;
    final bool started = await startAdsSdk(
      isWeb: true,
      platform: TargetPlatform.android,
      initialize: () async {
        starts++;
        return null;
      },
    );
    expect(started, isFalse);
    expect(starts, 0);
  });

  test('a platform other than Android never starts the SDK', () async {
    for (final TargetPlatform platform in <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.macOS,
    ]) {
      int starts = 0;
      final bool started = await startAdsSdk(
        isWeb: false,
        platform: platform,
        initialize: () async {
          starts++;
          return null;
        },
      );
      expect(started, isFalse, reason: '$platform');
      expect(starts, 0, reason: '$platform');
    }
  });

  test('an error the plugin raises on its own never escapes', () async {
    await startAdsSdk(
      isWeb: false,
      platform: TargetPlatform.android,
      initialize: () {
        unawaited(Future<void>.error(StateError('plugin init failed')));
        return Future<Object?>.value();
      },
    );
    await Future<void>.delayed(Duration.zero);
    // never escapes: an uncaught error would fail this test by itself.
  });

  test('a failed start returns false and throws nothing', () async {
    final bool started = await startAdsSdk(
      isWeb: false,
      platform: TargetPlatform.android,
      initialize: () async => throw StateError('no Play services'),
    );
    expect(started, isFalse);
  });
}
