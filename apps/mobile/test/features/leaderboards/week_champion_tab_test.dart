// NK420d_01
/// Script 420d: the week champion's celebration on the real leaderboard
/// screen.
///
/// `GET /weeks` served by the leaderboards harness over the real
/// `LeaderboardsApi`. The Week tab leads with the champion of the week just
/// crowned (and the second and third place) while the server's
/// `celebrate_until` is ahead, above the board and still there after walking
/// back a week; the month tab never asks for it; a week whose celebration
/// ended, and a refused `GET /weeks`, leave the board alone with no error.
///
/// The screen reads the clock, so the celebration ends are placed relative to
/// "now" (ten hours ahead, one hour behind) and the crowned week is the one
/// before the week of now, whatever day the test runs on.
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
import 'package:mobile/features/leaderboards/week_keys.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/leaderboards_harness.dart';

const String _c = 'leaderboards.weekChampion';

String _crownedWeek() =>
    WeekKeys.shifted(WeekKeys.mondayKeyOf(DateTime.now()), -1)!;

Future<LeaderboardsHarness> _open(
  WidgetTester tester, {
  Duration celebratesFor = const Duration(hours: 10),
  bool refuseWeeks = false,
  double textScale = 1,
}) async {
  final DateTime now = DateTime.now().toUtc();
  final String crowned = _crownedWeek();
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
        const FixtureLeaderboardDto(
          seasonId: 's-now',
          entries: <FixtureLeaderboardEntryDto>[],
        ).toJson(),
      );
    }
    if (path == '/weeks') {
      if (refuseWeeks) return http.Response('not found', 404);
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'champions': <Map<String, Object?>>[
          <String, Object?>{
            'week': crowned,
            'user_id': 'u-9',
            'display_name': 'Last Week Champ',
            'points': 99,
            'exact_count': 5,
            'decided_count': 50,
            'crowned_at': now.toIso8601String(),
            'celebrate_until': now.add(celebratesFor).toIso8601String(),
          },
        ],
        'podium': <Map<String, Object?>>[
          <String, Object?>{
            'week': crowned,
            'place': 2,
            'user_id': 'u-8',
            'display_name': 'Sara',
            'points': 80,
            'exact_count': 4,
            'decided_count': 50,
          },
        ],
      });
    }
    if (path.startsWith('/weeks/')) {
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'week': path.substring('/weeks/'.length),
        'starts_at': '2026-11-22T21:00:00.000Z',
        'ends_at': '2026-11-29T21:00:00.000Z',
        'is_over': false,
        'entries': <Map<String, Object?>>[
          <String, Object?>{
            'rank': 1,
            'user_id': 'u-1',
            'display_name': 'Player u-1',
            'points': 7,
            'exact_count': 1,
            'outcome_count': 1,
            'decided_count': 2,
            'fixtures_scored': 2,
          },
        ],
      });
    }
    return http.Response('not found', 404);
  });
  addTearDown(harness.dispose);
  // Tall, so the list builds the board's row under the celebration.
  tester.view.physicalSize = const Size(1080, 4800);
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
        locale: const Locale('en'),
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

Future<void> _openWeekTab(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('leaderboards.scope.2')));
  await tester.pumpAndSettle();
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

bool _askedForWeeks(LeaderboardsHarness harness) =>
    harness.captured.any((CapturedRequest c) => c.request.url.path == '/weeks');

void main() {
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));

  group('the week champion on the Week tab', () {
    testWidgets('leads the week board while the celebration runs', (
      tester,
    ) async {
      await _open(tester);
      await _openWeekTab(tester);
      expect(find.byKey(const Key('$_c.spotlight')), findsOneWidget);
      expect(_text(tester, '$_c.title'), en.weekChampionTitle);
      expect(_text(tester, '$_c.name'), 'Last Week Champ');
      expect(_text(tester, '$_c.podium.2.name'), 'Sara');
      expect(
        _text(tester, '$_c.range'),
        en.weekChampionCongratsLine(WeekKeys.rangeLabel(_crownedWeek(), 'en')),
      );
      // The board stays underneath, untouched.
      expect(
        find.byKey(const Key('leaderboards.week.item.u-1')),
        findsOneWidget,
      );
    });

    testWidgets('is not on the month tab, which never asks for it', (
      tester,
    ) async {
      final LeaderboardsHarness harness = await _open(tester);
      expect(find.byKey(const Key('$_c.spotlight')), findsNothing);
      expect(_askedForWeeks(harness), isFalse);
    });

    testWidgets('stays above the board when the bar walks back a week', (
      tester,
    ) async {
      await _open(tester);
      await _openWeekTab(tester);
      await tester.tap(find.byKey(const Key('leaderboards.week.previous')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('$_c.spotlight')), findsOneWidget);
      expect(
        find.byKey(const Key('leaderboards.week.item.u-1')),
        findsOneWidget,
      );
    });

    testWidgets('is gone once the celebration time has passed', (tester) async {
      await _open(tester, celebratesFor: const Duration(hours: -1));
      await _openWeekTab(tester);
      expect(find.byKey(const Key('$_c.spotlight')), findsNothing);
      expect(
        find.byKey(const Key('leaderboards.week.item.u-1')),
        findsOneWidget,
      );
    });

    testWidgets('a refused list leaves the board alone, with no error', (
      tester,
    ) async {
      await _open(tester, refuseWeeks: true);
      await _openWeekTab(tester);
      expect(find.byKey(const Key('$_c.spotlight')), findsNothing);
      expect(find.byKey(const Key('leaderboards.error')), findsNothing);
      expect(
        find.byKey(const Key('leaderboards.week.item.u-1')),
        findsOneWidget,
      );
    });

    testWidgets('fits a 360px phone at text x2', (tester) async {
      await _open(tester, textScale: 2);
      await _openWeekTab(tester);
      expect(find.byKey(const Key('$_c.spotlight')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
