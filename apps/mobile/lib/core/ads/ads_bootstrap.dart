/// Starts the Google Mobile Ads SDK (script 01, 2026-12-04).
///
/// The SDK is Android only here: the web build has no ads plugin to talk to
/// (the call would throw), and no other platform is built. Starting it draws
/// nothing; an ad appears only where a screen asks for one, and none does
/// yet. A failed start never reaches the player: the app is the same without
/// ads.
library;

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Whether this build can show ads: Android, and never the web.
bool adsSupported({bool isWeb = kIsWeb, TargetPlatform? platform}) =>
    !isWeb && (platform ?? defaultTargetPlatform) == TargetPlatform.android;

/// Starts the SDK and says whether it started.
///
/// Never throws. [initialize] replaces the SDK call in tests.
Future<bool> startAdsSdk({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<Object?> Function()? initialize,
}) async {
  if (!adsSupported(isWeb: isWeb, platform: platform)) return false;
  try {
    await (initialize ?? MobileAds.instance.initialize)();
    return true;
  } on Object catch (error) {
    debugPrint('ads: the SDK did not start: $error');
    return false;
  }
}
