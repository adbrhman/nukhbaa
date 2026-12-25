// NKadm05bb
/// «النتائج» (adm05bb) through the real page, providers and API clients, with only
/// the HTTP answers and the month's feed faked.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/screens/admin_results_page.dart';
import 'package:mobile/features/fixture_prediction/current_month_fixtures_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/tap_targets.dart';

CurrentMonthFixtureItemDto _item({int? home, int? away}) =>
    CurrentMonthFixtureItemDto(
      competitionId: 'c-1',
      competitionName: 'Premier League',
      seasonLabel: '10/2026',
      fixture: SeasonFixtureCardDto(
        seasonId: 's-10',
        fixtureId: 'f-wait',
        homeTeam: 'Arsenal',
        awayTeam: 'Chelsea',
        kickoffAt: DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 5))
            .toIso8601String(),
      ),
      resultHomeGoals: home,
      resultAwayGoals: away,
    );

/// The server's state as the three writes change it.
class _Server {
  bool recorded = false;
  bool scored = false;
  bool down = false;

  Future<http.Response> answer(http.Request request) async {
    if (down) return errorEnvelope(503, 'x.unavailable', 'down');
    switch ('${request.method} ${request.url.path}') {
      case 'GET /admin/fixture-score-counts':
        return okJsonObject(<String, Object?>{
          'schema_version': 1,
          'counts': <String, Object?>{if (scored) 'f-wait': 1},
        });
      case 'PUT /fixtures/f-wait/result':
        recorded = true;
        return http.Response(
          jsonEncode(<String, Object?>{
            'schema_version': 1,
            'fixture_id': 'f-wait',
            'home_goals': 2,
            'away_goals': 1,
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      case 'POST /fixtures/f-wait/score':
        scored = true;
        return okJsonObject(
          const FixtureScoresDto(
            fixtureId: 'f-wait',
            scores: <ParticipantFixtureScoreDto>[],
          ).toJson(),
        );
      case 'POST /fixtures/f-wait/ledger':
        return okJsonObject(
          const PostFixtureToLedgerResponseDto(
            fixtureId: 'f-wait',
            appendedEntries: <FixturePointEntryDto>[],
          ).toJson(),
        );
    }
    return errorEnvelope(404, 'test.unrouted', request.url.path);
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Server server, {
  Size size = const Size(900, 2400),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final AdminHarness harness = buildAdminHarness(server.answer);
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        currentMonthFixturesProvider.overrideWith(
          (ref) async => <CurrentMonthFixtureItemDto>[
            server.recorded ? _item(home: 2, away: 1) : _item(),
          ],
        ),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const Scaffold(body: AdminResultsPage()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectTapTargets(tester); // NKadm09d
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

const String _awaiting = 'admin.results.awaiting.f-wait';
const String _counted = 'admin.results.counted.f-wait';

void main() {
  testWidgets('a waiting match opens the result sheet, then is counted', (
    tester,
  ) async {
    await _pump(tester, _Server());
    expect(find.byKey(const Key(_awaiting)), findsOneWidget);
    expect(find.byKey(const Key(_counted)), findsNothing);

    await _tap(tester, _awaiting);
    await _tap(tester, 'admin.resultSheet.home.plus');
    await _tap(tester, 'admin.resultSheet.home.plus');
    await _tap(tester, 'admin.resultSheet.home.plus');
    await _tap(tester, 'admin.resultSheet.away.plus');
    await _tap(tester, 'admin.resultSheet.away.plus');
    await _tap(tester, 'admin.resultSheet.confirm');

    expect(find.byKey(const Key(_awaiting)), findsNothing);
    expect(find.byKey(const Key(_counted)), findsOneWidget);
    expect(find.textContaining('اعتُمدت النتيجة'), findsOneWidget);
  });

  testWidgets('the full form opens as its own page and closes', (tester) async {
    await _pump(tester, _Server());

    await _tap(tester, 'admin.results.manual');
    expect(find.byKey(const Key('admin.results.manualPage')), findsOneWidget);
    expect(find.byKey(const Key('admin.results.record')), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin.results.manualPage')), findsNothing);
  });

  testWidgets('phone at text x2: a failed count offers a retry', (
    tester,
  ) async {
    final _Server server = _Server()..down = true;
    await _pump(tester, server, size: const Size(360, 800), scale: 2);
    const String retry = 'admin.results.counted.retry';
    await tester.scrollUntilVisible(
      find.byKey(const Key(retry)),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);

    server.down = false;
    await _tap(tester, retry);
    expect(find.byKey(const Key(retry)), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
