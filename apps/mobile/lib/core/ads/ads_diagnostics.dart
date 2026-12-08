/// Says where the ad chain fails (script adf02b, 2026-12-08).
///
/// Every failure of the chain (consent update, consent message, permission
/// check, SDK start, banner load) used to end in a `debugPrint` nobody reads
/// on a phone without a debug cable. Here each failed step becomes one short
/// report for the error log, which only the owner reads.
///
/// Two rules come from the error log itself (plan `adf02a`):
///
/// * The log groups reports by error type and stack, never by the `where`
///   text, so every step has an exception type of its own; otherwise all
///   steps would melt into one group.
/// * The app sends at most 30 reports per run, shared with every other
///   error, so a step is reported once per [AdsDiagnostics] (one per run).
///
/// Nothing here touches a plugin, the log or the network: [AdsDiagnostics]
/// calls the sink it is given, and the wiring is the next script (adf02c).
/// Nothing throws.
library;

/// A step of the ad chain.
enum AdsStep {
  /// `requestConsentInfoUpdate` failed.
  consentUpdate('consent-update'),

  /// Loading or showing the consent message failed.
  consentForm('consent-form'),

  /// Reading `canRequestAds` failed.
  consentCheck('consent-check'),

  /// `canRequestAds` said no: no SDK start, no ad request. Not an exception
  /// of the plugin, but the very case that hides the banner without a trace.
  consentRefused('consent-refused'),

  /// `MobileAds.initialize` failed.
  sdkStart('sdk-start'),

  /// The banner did not load.
  bannerLoad('banner-load');

  const AdsStep(this.label);

  /// The short name written to the log.
  final String label;
}

/// Where the report goes: the failure and a short `where` text. The wiring
/// passes the error reporter of the app; tests pass a list.
typedef AdsReportSink = void Function(Object failure, String where);

/// A failed ad step. Each step has a subclass, so the error log tells the
/// steps apart by error type.
sealed class AdsStepFailure implements Exception {
  const AdsStepFailure(this.step, this.detail);

  /// The step that failed.
  final AdsStep step;

  /// The code and the text of the failure, cleaned by [adsStepDetail].
  final String detail;

  @override
  String toString() => '${step.label}: $detail';
}

/// [AdsStep.consentUpdate] failed.
final class AdsConsentUpdateFailure extends AdsStepFailure {
  /// Creates the failure.
  const AdsConsentUpdateFailure(String detail)
    : super(AdsStep.consentUpdate, detail);
}

/// [AdsStep.consentForm] failed.
final class AdsConsentFormFailure extends AdsStepFailure {
  /// Creates the failure.
  const AdsConsentFormFailure(String detail)
    : super(AdsStep.consentForm, detail);
}

/// [AdsStep.consentCheck] failed.
final class AdsConsentCheckFailure extends AdsStepFailure {
  /// Creates the failure.
  const AdsConsentCheckFailure(String detail)
    : super(AdsStep.consentCheck, detail);
}

/// [AdsStep.consentRefused]: the check answered no.
final class AdsConsentRefusedFailure extends AdsStepFailure {
  /// Creates the failure.
  const AdsConsentRefusedFailure(String detail)
    : super(AdsStep.consentRefused, detail);
}

/// [AdsStep.sdkStart] failed.
final class AdsSdkStartFailure extends AdsStepFailure {
  /// Creates the failure.
  const AdsSdkStartFailure(String detail) : super(AdsStep.sdkStart, detail);
}

/// [AdsStep.bannerLoad] failed.
final class AdsBannerLoadFailure extends AdsStepFailure {
  /// Creates the failure.
  const AdsBannerLoadFailure(String detail) : super(AdsStep.bannerLoad, detail);
}

/// The longest text of one failure, after cleaning.
const int adsDetailMaxLength = 200;

// An ad unit or app id (`ca-app-pub-123/456`, `ca-app-pub-123~456`).
final RegExp _adId = RegExp(r'ca-app-pub-\d+[/~]\d+');

// A device or advertising id written as a UUID.
final RegExp _uuid = RegExp(
  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{12}',
);

// A long run of digits (a publisher id, a device number).
final RegExp _longDigits = RegExp(r'\d{12,}');

final RegExp _spaces = RegExp(r'\s+');

/// Builds the text of one failure: the code, then the plugin's message,
/// cleaned and capped.
///
/// Pure. No ad unit id, no device id and no line breaks survive: the log
/// is read by the owner, but it must not hold an id of the player's phone.
/// [code] and [message] come from the plugin's error; [cause] is used for
/// the text when the plugin gave none.
String adsStepDetail({int? code, String? message, Object? cause}) {
  final String raw = (message != null && message.trim().isNotEmpty)
      ? message
      : (cause?.toString() ?? '');
  final String cleaned = raw
      .replaceAll(_adId, 'ca-app-pub-*')
      .replaceAll(_uuid, '<id>')
      .replaceAll(_longDigits, '<id>')
      .replaceAll(_spaces, ' ')
      .trim();
  final String text = cleaned.length > adsDetailMaxLength
      ? cleaned.substring(0, adsDetailMaxLength)
      : cleaned;
  final String head = code == null ? '' : 'code $code';
  if (head.isEmpty && text.isEmpty) return 'no detail';
  if (head.isEmpty) return text;
  if (text.isEmpty) return head;
  return '$head: $text';
}

/// The failure object of [step], with its own type.
AdsStepFailure adsStepFailure(AdsStep step, String detail) => switch (step) {
  AdsStep.consentUpdate => AdsConsentUpdateFailure(detail),
  AdsStep.consentForm => AdsConsentFormFailure(detail),
  AdsStep.consentCheck => AdsConsentCheckFailure(detail),
  AdsStep.consentRefused => AdsConsentRefusedFailure(detail),
  AdsStep.sdkStart => AdsSdkStartFailure(detail),
  AdsStep.bannerLoad => AdsBannerLoadFailure(detail),
};

/// The `where` text of a report: the step and the consent state the player
/// had then (`obtained`, `required`, `notRequired`, `unknown`), when known.
///
/// Pure. The error log keeps `where` after each sample.
String adsStepWhere(AdsStep step, {String? consent}) {
  final String state = (consent ?? '').replaceAll(_spaces, ' ').trim();
  return state.isEmpty
      ? 'ads ${step.label}'
      : 'ads ${step.label}; consent: $state';
}

/// Reports each failed step once.
///
/// Make one per run of the app. A second failure of the same step is
/// dropped: the log keeps the first, and the app's quota of reports is not
/// spent on a loop.
final class AdsDiagnostics {
  /// Creates a reporter that sends every report to [sink].
  AdsDiagnostics({required AdsReportSink sink}) : _sink = sink;

  final AdsReportSink _sink;
  final Set<AdsStep> _reported = <AdsStep>{};

  /// Reports that [step] failed and returns whether a report was sent.
  ///
  /// [code] and [message] are those of the plugin's error, [cause] the
  /// exception when it has no message, and [consent] the consent state.
  /// Never throws: a failing sink is swallowed.
  bool report(
    AdsStep step, {
    int? code,
    String? message,
    Object? cause,
    String? consent,
  }) {
    if (!_reported.add(step)) return false;
    try {
      _sink(
        adsStepFailure(
          step,
          adsStepDetail(code: code, message: message, cause: cause),
        ),
        adsStepWhere(step, consent: consent),
      );
    } on Object {
      // The report is a courtesy to the owner; it never reaches the player.
    }
    return true;
  }
}
