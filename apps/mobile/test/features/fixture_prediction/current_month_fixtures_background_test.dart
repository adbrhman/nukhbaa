/// The matches tab stops reading the feed while the app is in the
/// background, and reads it once on return when a match was in play during
/// the absence (additions plan R07c). Pumped through the real
/// [CurrentMonthFixturesScreen] over a faked socket.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/fixture_prediction/current_month_fixtures_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

const String _feedPath = '/feed/current-month-fixtures';

const List<AppLifecycleState> _away = <AppLifecycleState>[
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];

const List<AppLifecycleState> _back = <AppLifecycleState>[
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

Future<CurrentMonthFixturesHarness> _pump(
  WidgetTester tester,
  DateTime kickoff, {
  DateTime Function()? now,
}) async {
  final Map<String, Object?> item = CurrentMonthFixtureItemDto(
    competitionId: 'c-1',
    competitionName: 'Test League',
    seasonLabel: '09/2026',
    fixture: SeasonFixtureCardDto(
      seasonId: 's-1',
      fixtureId: 'f-1',
      homeTeam: 'Arsenal',
      awayTeam: 'Chelsea',
      kickoffAt: kickoff.toUtc().toIso8601String(),
    ),
  ).toJson();
  final harness = buildCurrentMonthFixturesHarness((request) async {
    final String path = request.url.path;
    if (path == _feedPath) return okJsonList(<Object?>[item]);
    if (path.endsWith('/prediction-distribution')) {
      return okJsonObject(const <String, Object?>{
        'schema_version': 1,
        'home_win_percentage': 50,
        'away_win_percentage': 50,
      });
    }
    return okJsonList(const <Object?>[]);
  });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: CurrentMonthFixturesScreen(now: now),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return harness;
}

int _reads(CurrentMonthFixturesHarness harness) => harness.captured
    .where((entry) => entry.request.url.path == _feedPath)
    .length;

Future<void> _send(WidgetTester tester, List<AppLifecycleState> states) async {
  for (final AppLifecycleState state in states) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _minutes(WidgetTester tester, int count) async {
  for (int i = 0; i < count; i++) {
    await tester.pump(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  testWidgets('no feed read in the background, one read on return', (
    tester,
  ) async {
    final harness = await _pump(
      tester,
      DateTime.now().subtract(const Duration(minutes: 10)),
    );
    expect(_reads(harness), 1);
    await _minutes(tester, 2);
    expect(_reads(harness), 2);

    await _send(tester, _away);
    await _minutes(tester, 5);
    expect(_reads(harness), 2);

    await _send(tester, _back);
    expect(_reads(harness), 3);
    await _minutes(tester, 2);
    expect(_reads(harness), 4);
  });

  testWidgets('an unfocused app keeps reading', (tester) async {
    final harness = await _pump(
      tester,
      DateTime.now().subtract(const Duration(minutes: 10)),
    );
    await _send(tester, const <AppLifecycleState>[AppLifecycleState.inactive]);
    await _minutes(tester, 2);
    expect(_reads(harness), 2);
    await _send(tester, const <AppLifecycleState>[AppLifecycleState.resumed]);
    expect(_reads(harness), 2);
  });

  testWidgets('no read on return when nothing was played', (tester) async {
    final harness = await _pump(
      tester,
      DateTime.now().add(const Duration(days: 30)),
    );
    await _send(tester, _away);
    await _minutes(tester, 5);
    await _send(tester, _back);
    expect(_reads(harness), 1);
  });

  testWidgets('a match played while away is read on return', (tester) async {
    final DateTime start = DateTime.now();
    DateTime clock = start;
    final harness = await _pump(
      tester,
      start.add(const Duration(hours: 1)),
      now: () => clock,
    );
    await _send(tester, _away);
    clock = start.add(const Duration(hours: 5));
    await _send(tester, _back);
    expect(_reads(harness), 2);
  });
}
