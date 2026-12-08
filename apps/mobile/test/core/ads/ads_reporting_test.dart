/// The ad steps that failed reach the app's error reporter, once each, and
/// nothing happens where no reporter is installed.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/ads/ads_diagnostics.dart';
import 'package:mobile/core/ads/ads_reporting.dart';
import 'package:mobile/core/error/error_reporter.dart';
import 'package:shared/shared.dart';

final class _Server {
  final List<ClientErrorReportDto> received = <ClientErrorReportDto>[];

  Future<Result<ClientErrorReportAckDto>> send(
    ClientErrorReportDto report,
  ) async {
    received.add(report);
    return const Result.ok(ClientErrorReportAckDto(problemCode: 'XXXX'));
  }
}

ClientErrorReporter _reporter(_Server server) => ClientErrorReporter(
  send: server.send,
  build: 'abc1234',
  store: MemoryPendingErrorStore(),
  installId: () async => 'install-1',
  deviceSummary: () async =>
      const DeviceSummary(device: 'samsung SM-A105F', os: 'Android 11'),
  source: 'android',
);

void main() {
  setUp(resetAdsDiagnosticsForTest);
  tearDown(() {
    ClientErrorReporter.instance = null;
    resetAdsDiagnosticsForTest();
  });

  test('a failed step reaches the error log with its own type', () async {
    final _Server server = _Server();
    final ClientErrorReporter reporter = _reporter(server);
    ClientErrorReporter.instance = reporter;

    adsDiagnostics.report(
      AdsStep.bannerLoad,
      code: 3,
      message: 'No fill',
      consent: 'obtained',
    );
    adsDiagnostics.report(AdsStep.sdkStart, cause: StateError('boom'));
    await reporter.drain();

    expect(server.received.length, 2);
    final ClientErrorReportDto banner = server.received.firstWhere(
      (ClientErrorReportDto r) => r.errorType == 'AdsBannerLoadFailure',
    );
    expect(banner.message, 'banner-load: code 3: No fill');
    expect(banner.route, 'ads banner-load; consent: obtained');
    expect(banner.fatal, isFalse);
    expect(
      server.received.map((ClientErrorReportDto r) => r.errorType),
      containsAll(<String>['AdsBannerLoadFailure', 'AdsSdkStartFailure']),
    );
  });

  test('the same step is sent once per run', () async {
    final _Server server = _Server();
    final ClientErrorReporter reporter = _reporter(server);
    ClientErrorReporter.instance = reporter;

    adsDiagnostics.report(AdsStep.bannerLoad, code: 3);
    adsDiagnostics.report(AdsStep.bannerLoad, code: 3);
    await reporter.drain();
    expect(server.received.length, 1);

    resetAdsDiagnosticsForTest();
    adsDiagnostics.report(AdsStep.bannerLoad, code: 3);
    await reporter.drain();
    expect(server.received.length, 2);
  });

  test('with no reporter installed nothing is sent and nothing throws', () {
    ClientErrorReporter.instance = null;
    expect(adsDiagnostics.report(AdsStep.consentRefused), isTrue);
  });
}
