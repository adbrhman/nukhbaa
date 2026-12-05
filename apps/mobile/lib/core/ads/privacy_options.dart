/// The privacy options entry point (script 07b, 2026-12-05).
///
/// Where the law asks for a consent message (the EEA, the UK and
/// Switzerland) the SDK also says that the player must be able to open the
/// choices again later. [privacyOptionsRequired] reads that answer and
/// [showPrivacyOptions] opens Google's own form. Like the rest of this
/// folder nothing here throws: a failure only means the entry stays hidden or
/// the form does not open.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ads_bootstrap.dart';

Future<PrivacyOptionsRequirementStatus> _readStatus() =>
    ConsentInformation.instance.getPrivacyOptionsRequirementStatus();

Future<void> _openForm() {
  final Completer<void> done = Completer<void>();
  ConsentForm.showPrivacyOptionsForm((FormError? error) {
    if (done.isCompleted) return;
    if (error == null) {
      done.complete();
    } else {
      done.completeError(StateError(error.message));
    }
  });
  return done.future;
}

/// Says whether the player must be able to reopen the consent choices.
///
/// False on the web and off Android, and whenever the SDK says no, does not
/// know, or fails. Never throws. [status] replaces the plugin call in tests.
Future<bool> privacyOptionsRequired({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<PrivacyOptionsRequirementStatus> Function()? status,
}) {
  if (!adsSupported(isWeb: isWeb, platform: platform)) {
    return Future<bool>.value(false);
  }
  final Completer<bool> result = Completer<bool>();
  void finish(bool needed) {
    if (!result.isCompleted) result.complete(needed);
  }

  Future<void> run() async {
    try {
      final PrivacyOptionsRequirementStatus current =
          await (status ?? _readStatus)();
      finish(current == PrivacyOptionsRequirementStatus.required);
    } on Object catch (error) {
      debugPrint('ads: the privacy options status is unknown: $error');
      finish(false);
    }
  }

  // The plugin may report a failure nobody awaits, so it is caught here as
  // well and never reaches the app (nor a widget test that builds a page).
  runZonedGuarded<void>(() => unawaited(run()), (Object error, StackTrace _) {
    debugPrint('ads: the privacy options plugin reported: $error');
    finish(false);
  });
  return result.future;
}

/// Opens Google's privacy options form and says whether it opened without an
/// error. Never throws. [show] replaces the plugin call in tests.
Future<bool> showPrivacyOptions({
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
  Future<void> Function()? show,
}) {
  if (!adsSupported(isWeb: isWeb, platform: platform)) {
    return Future<bool>.value(false);
  }
  final Completer<bool> result = Completer<bool>();
  void finish(bool opened) {
    if (!result.isCompleted) result.complete(opened);
  }

  Future<void> run() async {
    try {
      await (show ?? _openForm)();
      finish(true);
    } on Object catch (error) {
      debugPrint('ads: the privacy options form did not open: $error');
      finish(false);
    }
  }

  runZonedGuarded<void>(() => unawaited(run()), (Object error, StackTrace _) {
    debugPrint('ads: the privacy options plugin reported: $error');
    finish(false);
  });
  return result.future;
}
