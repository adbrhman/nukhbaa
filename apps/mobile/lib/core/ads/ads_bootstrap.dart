/// Starts the Google Mobile Ads SDK (script 01, 2026-12-04).
///
/// The SDK is Android only here: the web build has no ads plugin to talk to
/// (the call would throw), and no other platform is built. Starting it draws
/// nothing; an ad appears only where a screen asks for one, and none does
/// yet. A failed start never reaches the player: the app is the same without
/// ads.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ads_diagnostics.dart';
import 'ads_reporting.dart';

/// Whether this build can show ads: Android, and never the web.
bool adsSupported({bool isWeb = kIsWeb, TargetPlatform? platform}) =>
    !isWeb && (platform ?? defaultTargetPlatform) == TargetPlatform.android;

/// Starts the SDK and says whether it started.
///
/// Never throws. [initialize] replaces the SDK call in tests. A start that
/// fails goes to [diagnostics], the shared one of this run when absent.
Future<bool> startAdsSdk({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<Object?> Function()? initialize,
  AdsDiagnostics? diagnostics,
}) async {
  if (!adsSupported(isWeb: isWeb, platform: platform)) return false;
  final Completer<bool> result = Completer<bool>();
  void finish(bool started) {
    if (!result.isCompleted) result.complete(started);
  }

  Future<void> start() async {
    try {
      await (initialize ?? MobileAds.instance.initialize)();
      finish(true);
    } on Object catch (error) {
      debugPrint('ads: the SDK did not start: $error');
      (diagnostics ?? adsDiagnostics).report(AdsStep.sdkStart, cause: error);
      finish(false);
    }
  }

  // The plugin sends a message of its own when first touched and nobody
  // awaits it, so its failure is no exception of the call above. Caught
  // here, it never reaches the app (nor a widget test that builds the shell).
  runZonedGuarded<void>(() => unawaited(start()), (Object error, StackTrace _) {
    debugPrint('ads: the SDK reported: $error');
    (diagnostics ?? adsDiagnostics).report(
      AdsStep.sdkStart,
      message: 'uncaught: $error',
    );
    finish(false);
  });
  return result.future;
}
