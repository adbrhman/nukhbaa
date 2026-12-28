/// Why a waiting match has no result (rdm03c): the real provider and client
/// over a faked socket, on a 360px phone with text twice as large.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/widgets/admin_awaiting_results.dart';
import 'package:mobile/features/fixture_prediction/current_month_fixtures_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';

CurrentMonthFixtureItemDto _item(String id) => CurrentMonthFixtureItemDto(
  competitionId: 'c-1',
  competitionName: 'Premier League',
  seasonLabel: '12/2026',
  fixture: SeasonFixtureCardDto(
    seasonId: 's-12',
    fixtureId: id,
    homeTeam: 'Arsenal',
    awayTeam: 'Chelsea',
    kickoffAt: DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 8))
        .toIso8601String(),
  ),
);

Future<void> _pump(WidgetTester tester, AdminHarness harness) async {
  tester.view.physicalSize = const Size(360, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        currentMonthFixturesProvider.overrideWith(
          (ref) async => <CurrentMonthFixtureItemDto>[
            _item('f-late'),
            _item('f-plain'),
          ],
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AdminAwaitingResults(onPick: (_) {}),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a match the server gave a reason for says it', (tester) async {
    final AdminHarness harness = buildAdminHarness((request) async {
      if (request.url.path == '/admin/result-exceptions') {
        return http.Response(
          jsonEncode(<String, Object?>{
            'items': <Object?>[
              <String, Object?>{
                'fixture_id': 'f-late',
                'reason': 'postponed',
                'kickoff_at': '2026-12-20T15:00:00.000Z',
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return errorEnvelope(404, 'test.unrouted', request.url.path);
    });
    addTearDown(harness.dispose);
    await _pump(tester, harness);

    expect(
      find.byKey(const Key('admin.results.awaiting.reason.f-late')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.results.awaiting.f-plain')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.results.awaiting.reason.f-plain')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed read leaves the list without reasons', (tester) async {
    final AdminHarness harness = buildAdminHarness(
      (request) async => errorEnvelope(404, 'test.unrouted', request.url.path),
    );
    addTearDown(harness.dispose);
    await _pump(tester, harness);

    expect(
      find.byKey(const Key('admin.results.awaiting.f-late')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('admin.results.awaiting.reason.f-late')),
      findsNothing,
    );
  });
}
