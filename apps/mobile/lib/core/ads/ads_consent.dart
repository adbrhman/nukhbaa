/// Asks for the player's consent before any ad is requested (script 07a,
/// 2026-12-05).
///
/// Google's User Messaging Platform (UMP) lives inside `google_mobile_ads`.
/// It says whether the law where the player is (the EEA, the UK and
/// Switzerland) asks for a consent message, and shows the message the owner
/// made in AdMob under Privacy & messaging. Where consent is missing the SDK
/// may not request ads, so it is not started. Elsewhere no message is shown
/// and ads may be requested at once.
///
/// Like [startAdsSdk], nothing here throws and nothing reaches the player: a
/// failure only means no ads.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ads_bootstrap.dart';

Future<void> _updateConsentInfo() {
  final Completer<void> done = Completer<void>();
  ConsentInformation.instance.requestConsentInfoUpdate(
    ConsentRequestParameters(),
    () {
      if (!done.isCompleted) done.complete();
    },
    (FormError error) {
      if (!done.isCompleted) done.completeError(StateError(error.message));
    },
  );
  return done.future;
}

Future<void> _showConsentFormIfRequired() {
  final Completer<void> done = Completer<void>();
  ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
    if (done.isCompleted) return;
    if (error == null) {
      done.complete();
    } else {
      done.completeError(StateError(error.message));
    }
  });
  return done.future;
}

Future<bool> _canRequestAds() => ConsentInformation.instance.canRequestAds();

/// Reads the consent state, shows the consent message when the law asks for
/// one, and says whether ads may be requested.
///
/// Never throws. [updateInfo], [showFormIfRequired] and [canRequestAds]
/// replace the plugin calls in tests.
Future<bool> gatherAdsConsent({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<void> Function()? updateInfo,
  Future<void> Function()? showFormIfRequired,
  Future<bool> Function()? canRequestAds,
}) {
  if (!adsSupported(isWeb: isWeb, platform: platform)) {
    return Future<bool>.value(false);
  }
  final Completer<bool> result = Completer<bool>();
  void finish(bool mayRequest) {
    if (!result.isCompleted) result.complete(mayRequest);
  }

  Future<void> run() async {
    try {
      bool updated = true;
      try {
        await (updateInfo ?? _updateConsentInfo)();
      } on Object catch (error) {
        updated = false;
        debugPrint('ads: the consent state did not update: $error');
      }
      // Without a fresh state there is no message to show: what the player
      // answered on an earlier launch still decides.
      if (updated) {
        try {
          await (showFormIfRequired ?? _showConsentFormIfRequired)();
        } on Object catch (error) {
          debugPrint('ads: the consent message did not complete: $error');
        }
      }
      finish(await (canRequestAds ?? _canRequestAds)());
    } on Object catch (error) {
      debugPrint('ads: the consent check failed: $error');
      finish(false);
    }
  }

  // The plugin sends messages nobody awaits, so its failure is no exception
  // of the calls above. Caught here, it never reaches the app (nor a widget
  // test that builds the shell).
  runZonedGuarded<void>(() => unawaited(run()), (Object error, StackTrace _) {
    debugPrint('ads: the consent plugin reported: $error');
    finish(false);
  });
  return result.future;
}

Future<bool>? _running;

/// Gathers consent, then starts the ads SDK; says whether ads may now be
/// requested.
///
/// One answer is shared by every caller of a run of the app (the app start
/// and the banner both ask), so the message is never shown twice at once. A
/// refusal or a failure is not remembered: the next call asks again.
///
/// Never throws. [gather] and [start] replace the real steps in tests.
Future<bool> startAdsWithConsent({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<bool> Function()? gather,
  Future<bool> Function()? start,
}) {
  final Future<bool>? running = _running;
  if (running != null) return running;
  final Future<bool> next = _consentThenStart(
    isWeb: isWeb,
    platform: platform,
    gather: gather,
    start: start,
  );
  _running = next;
  unawaited(
    next.then((bool started) {
      if (!started && identical(_running, next)) _running = null;
    }),
  );
  return next;
}

// Plain no-argument forms of the two real steps, so `gather ?? _gatherDefault`
// is one function type and a call through it is checked.
Future<bool> _gatherDefault() => gatherAdsConsent();

Future<bool> _startDefault() => startAdsSdk();

Future<bool> _consentThenStart({
  required bool isWeb,
  required TargetPlatform? platform,
  required Future<bool> Function()? gather,
  required Future<bool> Function()? start,
}) async {
  if (!adsSupported(isWeb: isWeb, platform: platform)) return false;
  try {
    final bool mayRequest = await (gather ?? _gatherDefault)();
    if (!mayRequest) return false;
    return await (start ?? _startDefault)();
  } on Object catch (error) {
    debugPrint('ads: the start with consent failed: $error');
    return false;
  }
}

/// Forgets the answer shared by [startAdsWithConsent], so a test starts clean.
@visibleForTesting
void resetAdsStartForTest() => _running = null;
