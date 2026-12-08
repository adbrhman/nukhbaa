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
import 'ads_diagnostics.dart';
import 'ads_reporting.dart';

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

// The consent state in a word (`obtained`, `required`, `notRequired`,
// `unknown`), for the report of a failed step.
Future<String?> _consentState() async {
  final Object status = await ConsentInformation.instance.getConsentStatus();
  return status.toString().split('.').last;
}

// Reports a failed step with the consent state of that moment. Nobody waits
// for it and it never throws: the state is read only to be written down, and
// a state that cannot be read is left out.
void _reportStep(
  AdsDiagnostics diagnostics,
  AdsStep step,
  Future<String?> Function() consentState, {
  Object? cause,
  String? message,
}) {
  Future<void> send() async {
    String? state;
    try {
      state = await consentState();
    } on Object {
      // No state is better than no report.
    }
    diagnostics.report(step, cause: cause, message: message, consent: state);
  }

  unawaited(send());
}

/// Reads the consent state, shows the consent message when the law asks for
/// one, and says whether ads may be requested.
///
/// Never throws. [updateInfo], [showFormIfRequired] and [canRequestAds]
/// replace the plugin calls in tests. A failed step goes to [diagnostics]
/// (the shared one of this run when absent) with the state [consentState]
/// reads.
Future<bool> gatherAdsConsent({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<void> Function()? updateInfo,
  Future<void> Function()? showFormIfRequired,
  Future<bool> Function()? canRequestAds,
  AdsDiagnostics? diagnostics,
  Future<String?> Function()? consentState,
}) {
  if (!adsSupported(isWeb: isWeb, platform: platform)) {
    return Future<bool>.value(false);
  }
  final AdsDiagnostics reporter = diagnostics ?? adsDiagnostics;
  final Future<String?> Function() state = consentState ?? _consentState;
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
        _reportStep(reporter, AdsStep.consentUpdate, state, cause: error);
      }
      // Without a fresh state there is no message to show: what the player
      // answered on an earlier launch still decides.
      if (updated) {
        try {
          await (showFormIfRequired ?? _showConsentFormIfRequired)();
        } on Object catch (error) {
          debugPrint('ads: the consent message did not complete: $error');
          _reportStep(reporter, AdsStep.consentForm, state, cause: error);
        }
      }
      final bool mayRequest = await (canRequestAds ?? _canRequestAds)();
      if (!mayRequest) {
        _reportStep(
          reporter,
          AdsStep.consentRefused,
          state,
          message: updated ? 'after a fresh state' : 'after a failed update',
        );
      }
      finish(mayRequest);
    } on Object catch (error) {
      debugPrint('ads: the consent check failed: $error');
      _reportStep(reporter, AdsStep.consentCheck, state, cause: error);
      finish(false);
    }
  }

  // The plugin sends messages nobody awaits, so its failure is no exception
  // of the calls above. Caught here, it never reaches the app (nor a widget
  // test that builds the shell).
  runZonedGuarded<void>(() => unawaited(run()), (Object error, StackTrace _) {
    debugPrint('ads: the consent plugin reported: $error');
    reporter.report(AdsStep.consentCheck, message: 'uncaught: $error');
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
