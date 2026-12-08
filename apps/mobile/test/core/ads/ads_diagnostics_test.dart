/// Each failed ad step is reported once, with a type and a text of its own,
/// and no id of the player's phone or of the ad account reaches the log.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ads_diagnostics.dart';

class _Sent {
  final List<Object> failures = <Object>[];
  final List<String> wheres = <String>[];

  void call(Object failure, String where) {
    failures.add(failure);
    wheres.add(where);
  }
}

void main() {
  test('every step has an error type of its own', () {
    final Set<String> types = <String>{
      for (final AdsStep step in AdsStep.values)
        adsStepFailure(step, 'x').runtimeType.toString(),
    };
    expect(types.length, AdsStep.values.length);
  });

  test('a failure knows its step and says it first', () {
    for (final AdsStep step in AdsStep.values) {
      final AdsStepFailure failure = adsStepFailure(step, 'code 3: No fill');
      expect(failure, isA<Exception>());
      expect(failure.step, step);
      expect(failure.toString(), '${step.label}: code 3: No fill');
    }
  });

  test('a step is reported once per run, the others still are', () {
    final _Sent sent = _Sent();
    final AdsDiagnostics diagnostics = AdsDiagnostics(sink: sent.call);

    expect(diagnostics.report(AdsStep.bannerLoad, code: 3), isTrue);
    expect(diagnostics.report(AdsStep.bannerLoad, code: 3), isFalse);
    expect(diagnostics.report(AdsStep.bannerLoad, code: 0), isFalse);
    expect(diagnostics.report(AdsStep.sdkStart, message: 'boom'), isTrue);

    expect(sent.failures.length, 2);
    expect(sent.failures[0], isA<AdsBannerLoadFailure>());
    expect(sent.failures[1], isA<AdsSdkStartFailure>());
  });

  test('a new run reports the same step again', () {
    final _Sent sent = _Sent();
    final AdsDiagnostics first = AdsDiagnostics(sink: sent.call);
    final AdsDiagnostics second = AdsDiagnostics(sink: sent.call);

    expect(first.report(AdsStep.consentRefused), isTrue);
    expect(second.report(AdsStep.consentRefused), isTrue);
    expect(sent.failures.length, 2);
  });

  test('the report holds the step, the code, the text and the consent', () {
    final _Sent sent = _Sent();
    AdsDiagnostics(sink: sent.call).report(
      AdsStep.consentUpdate,
      code: 2,
      message: 'Network error',
      consent: 'required',
    );

    expect(
      sent.failures.single.toString(),
      'consent-update: code 2: Network error',
    );
    expect(sent.wheres.single, 'ads consent-update; consent: required');
  });

  test('without a consent state the where text names the step only', () {
    expect(adsStepWhere(AdsStep.bannerLoad), 'ads banner-load');
    expect(adsStepWhere(AdsStep.bannerLoad, consent: '  '), 'ads banner-load');
    expect(
      adsStepWhere(AdsStep.sdkStart, consent: 'not\nRequired'),
      'ads sdk-start; consent: not Required',
    );
  });

  test('no ad id and no device id survive', () {
    final String detail = adsStepDetail(
      code: 3,
      message:
          'Unit ca-app-pub-7361358458126788/4086046558 of '
          'ca-app-pub-7361358458126788~5848674031 for '
          '123e4567-e89b-12d3-a456-426614174000 and 1234567890123456',
    );

    expect(detail, isNot(contains('7361358458126788')));
    expect(detail, isNot(contains('4086046558')));
    expect(detail, isNot(contains('5848674031')));
    expect(detail, isNot(contains('123e4567')));
    expect(detail, isNot(contains('1234567890123456')));
    expect(detail, contains('ca-app-pub-*'));
    expect(detail, startsWith('code 3: '));
  });

  test('line breaks and runs of spaces become one space', () {
    expect(adsStepDetail(message: ' a\n  b\tc '), 'a b c');
  });

  test('the text is capped', () {
    final String detail = adsStepDetail(code: 3, message: 'x' * 500);
    expect(detail, 'code 3: ${'x' * adsDetailMaxLength}');
  });

  test('the cause gives the text when the plugin gave none', () {
    expect(
      adsStepDetail(code: 1, cause: StateError('no activity')),
      'code 1: Bad state: no activity',
    );
    expect(adsStepDetail(message: '  ', cause: 'late'), 'late');
  });

  test('a code alone, or nothing at all, still says something', () {
    expect(adsStepDetail(code: 3), 'code 3');
    expect(adsStepDetail(), 'no detail');
    expect(adsStepDetail(message: ''), 'no detail');
  });

  test('a failing sink never reaches the caller', () {
    int calls = 0;
    final AdsDiagnostics diagnostics = AdsDiagnostics(
      sink: (Object failure, String where) {
        calls++;
        throw StateError('the log is down');
      },
    );

    expect(diagnostics.report(AdsStep.sdkStart), isTrue);
    expect(diagnostics.report(AdsStep.sdkStart), isFalse);
    expect(calls, 1);
  });
}
