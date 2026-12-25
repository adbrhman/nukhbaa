// NKscr03a
/// The leaderboards page scrolls as one: the head goes up with the finger and
/// the scope pills stay pinned, on a 360px phone at text x1 and x2.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/features/fixture_prediction/current_month_fixtures_providers.dart';
import 'package:mobile/features/leaderboards/leaderboards_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/leaderboards_harness.dart';

Future<LeaderboardsHarness> _open(
  WidgetTester tester,
  Locale locale, {
  double textScale = 1,
}) async {
  final DateTime now = DateTime.now().toUtc();
  final ActiveSeasonDto season = ActiveSeasonDto(
    competitionId: 'c-1',
    competitionName: 'Monthly',
    seasonId: 's-now',
    seasonLabel: '12/2026',
    startAt: now.subtract(const Duration(days: 35)).toIso8601String(),
    endAt: now.add(const Duration(days: 30)).toIso8601String(),
  );
  final LeaderboardsHarness harness = buildLeaderboardsHarness((
    http.Request request,
  ) async {
    final String path = request.url.path;
    if (path == '/champions') {
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'champions': <Map<String, Object?>>[],
      });
    }
    if (path == '/seasons/s-now/fixture-leaderboard') {
      return okJsonObject(
        FixtureLeaderboardDto(
          seasonId: 's-now',
          entries: <FixtureLeaderboardEntryDto>[
            for (int i = 1; i <= 40; i++)
              FixtureLeaderboardEntryDto(
                rank: i,
                participantId: 'p-$i',
                displayName: 'Player $i',
                totalPoints: 100 - i,
                fixturesScored: 10,
              ),
          ],
        ).toJson(),
      );
    }
    return http.Response('not found', 404);
  });
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        activeSeasonsProvider.overrideWith(
          (ref) async => <ActiveSeasonDto>[season],
        ),
        // Never answers: the season stays visible.
        currentMonthFixturesProvider.overrideWith(
          (ref) => Completer<List<CurrentMonthFixtureItemDto>>().future,
        ),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const LeaderboardsScreen(userId: 'u-me'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

void main() {
  for (final double scale in <double>[1, 2]) {
    testWidgets('text x$scale: the head scrolls away, the pills stay', (
      tester,
    ) async {
      await _open(tester, const Locale('ar'), textScale: scale);
      expect(find.byKey(const Key('leaderboards.page.scroll')), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('leaderboards.title')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();

      final Finder pinned = find.byKey(const Key('leaderboards.scope.pinned'));
      expect(pinned, findsOneWidget);
      expect(tester.getTopLeft(pinned).dy, lessThan(10));
      expect(tester.takeException(), isNull);
    });
  }
}
