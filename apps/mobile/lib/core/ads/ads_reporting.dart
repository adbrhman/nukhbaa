/// Sends the ad steps that failed to the error log (script adf02c,
/// 2026-12-08).
///
/// [AdsDiagnostics] (adf02b) decides what is reported and how often; this
/// file gives it the app's error reporter. The error log is read by the
/// owner only. Before the reporter is installed, and in tests, nothing is
/// sent.
library;

import 'package:flutter/foundation.dart';

import '../error/error_reporter.dart';
import 'ads_diagnostics.dart';

void _sendToErrorLog(Object failure, String where) {
  ClientErrorReporter.instance?.reportException(failure, null, where: where);
}

AdsDiagnostics? _run;

/// The diagnostics of this run of the app: one per run, so a step is
/// reported once however many parts of the ad chain ask.
AdsDiagnostics get adsDiagnostics =>
    _run ??= AdsDiagnostics(sink: _sendToErrorLog);

/// Forgets the reports made so far, so a test starts clean.
@visibleForTesting
void resetAdsDiagnosticsForTest() => _run = null;
