// NK419d_01
/// Script 419d: the Week tab on the real leaderboard screen.
///
/// The pill order (month, day, week, season, friends), the week bar in place
/// of the period line, the board of the week asked from the server, the walk
/// back to the first week the bar offers and the stop there, the way back to
/// this week, and a 360px phone at text x2 with five pills.
///
/// The screen reads the clock, so the season is built around "now": it opened
/// 35 days ago, which makes the first week the bar offers exactly five weeks
/// before the current one whatever day the test runs on.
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
        const FixtureLeaderboardDto(
          seasonId: 's-now',
          entries: <FixtureLeaderboardEntryDto>[],
        ).toJson(),
      );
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

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

VoidCallback? _onPressed(WidgetTester tester, String key) =>
    tester.widget<IconButton>(find.byKey(Key(key))).onPressed;

Set<String> _weekPaths(LeaderboardsHarness harness) => <String>{
  for (final CapturedRequest c in harness.captured)
    if (c.request.url.path.startsWith('/weeks/')) c.request.url.path,
};

void main() {
  final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));

  group('the pills', () {
    testWidgets('English: month, day, week, season, friends', (tester) async {
      await _open(tester, const Locale('en'));
      final List<String> names = <String>[
        en.leaderboardScopeMonth,
        en.leaderboardScopeDay,
        en.leaderboardScopeWeek,
        en.leaderboardScopeSeason,
        en.leaderboardScopeFriends,
      ];
      for (int i = 0; i < names.length; i++) {
        expect(
          find.descendant(
            of: find.byKey(Key('leaderboards.scope.$i')),
            matching: find.text(names[i]),
          ),
          findsOneWidget,
          reason: 'pill $i',
        );
      }
      expect(find.byKey(const Key('leaderboards.scope.5')), findsNothing);
    });

    testWidgets('Arabic: the week pill sits between the day and the season', (
      tester,
    ) async {
      await _open(tester, const Locale('ar'));
      expect(
        find.descendant(
          of: find.byKey(const Key('leaderboards.scope.2')),
          matching: find.text(ar.leaderboardScopeWeek),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('leaderboards.scope.3')),
          matching: find.text(ar.leaderboardScopeSeason),
        ),
        findsOneWidget,
      );
    });
  });

  group('the Week tab', () {
    testWidgets('opens on this week: its subtitle, its bar and its board', (
      tester,
    ) async {
      final LeaderboardsHarness harness = await _open(
        tester,
        const Locale('en'),
      );
      final String current = WeekKeys.mondayKeyOf(DateTime.now());
      expect(find.byKey(const Key('leaderboards.period')), findsOneWidget);

      await tester.tap(find.byKey(const Key('leaderboards.scope.2')));
      await tester.pumpAndSettle();

      expect(
        _text(tester, 'leaderboards.subtitle'),
        en.leaderboardSubtitleWeek,
      );
      // The week bar takes the period line's place.
      expect(find.byKey(const Key('leaderboards.period')), findsNothing);
      expect(find.byKey(const Key('leaderboards.week.label')), findsOneWidget);
      expect(_onPressed(tester, 'leaderboards.week.next'), isNull);
      expect(_onPressed(tester, 'leaderboards.week.previous'), isNotNull);
      expect(find.byKey(const Key('leaderboards.week.current')), findsNothing);
      expect(_weekPaths(harness), <String>{'/weeks/$current'});
      expect(
        find.byKey(const Key('leaderboards.week.item.u-1')),
        findsOneWidget,
      );
    });

    testWidgets('it walks back to the first week of the month and stops', (
      tester,
    ) async {
      final LeaderboardsHarness harness = await _open(
        tester,
        const Locale('en'),
      );
      final String current = WeekKeys.mondayKeyOf(DateTime.now());
      await tester.tap(find.byKey(const Key('leaderboards.scope.2')));
      await tester.pumpAndSettle();

      for (int back = 1; back <= 5; back++) {
        await tester.tap(find.byKey(const Key('leaderboards.week.previous')));
        await tester.pumpAndSettle();
        expect(
          _weekPaths(harness),
          contains('/weeks/${WeekKeys.shifted(current, -back)}'),
        );
      }

      expect(_onPressed(tester, 'leaderboards.week.previous'), isNull);
      expect(_onPressed(tester, 'leaderboards.week.next'), isNotNull);
      expect(
        find.byKey(const Key('leaderboards.week.item.u-1')),
        findsOneWidget,
      );
      // Nothing before the first week was asked for.
      expect(
        _weekPaths(harness).contains('/weeks/${WeekKeys.shifted(current, -6)}'),
        isFalse,
      );
    });

    testWidgets('«this week» brings the current week back', (tester) async {
      final LeaderboardsHarness harness = await _open(
        tester,
        const Locale('en'),
      );
      final String current = WeekKeys.mondayKeyOf(DateTime.now());
      await tester.tap(find.byKey(const Key('leaderboards.scope.2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leaderboards.week.previous')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leaderboards.week.previous')));
      await tester.pumpAndSettle();
      final String? twoBack = WeekKeys.shifted(current, -2);
      expect(_weekPaths(harness), contains('/weeks/$twoBack'));

      await tester.tap(find.byKey(const Key('leaderboards.week.current')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leaderboards.week.current')), findsNothing);
      expect(_onPressed(tester, 'leaderboards.week.next'), isNull);
    });

    testWidgets('going back to the month brings the period line back', (
      tester,
    ) async {
      await _open(tester, const Locale('en'));
      await tester.tap(find.byKey(const Key('leaderboards.scope.2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('leaderboards.scope.0')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leaderboards.week.label')), findsNothing);
      expect(find.byKey(const Key('leaderboards.period')), findsOneWidget);
      expect(
        _text(tester, 'leaderboards.subtitle'),
        en.leaderboardSubtitleMonth,
      );
    });

    for (final Locale locale in <Locale>[
      const Locale('ar'),
      const Locale('en'),
    ]) {
      testWidgets('fits a 360px phone at text x2 (${locale.languageCode})', (
        tester,
      ) async {
        // The overflow report keeps its details (the widget, its parents)
        // in the error's collector, not in the exception: hook the handler.
        final List<String> reports = <String>[];
        final previous = FlutterError.onError;
        FlutterError.onError = (FlutterErrorDetails details) {
          reports.add(details.toString());
          previous?.call(details);
        };
        await _open(tester, locale, textScale: 2);
        await tester.tap(find.byKey(const Key('leaderboards.scope.2')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('leaderboards.week.previous')));
        await tester.pumpAndSettle();

        FlutterError.onError = previous;
        final List<String> errors = <String>[];
        Object? thrown;
        while ((thrown = tester.takeException()) != null) {
          errors.add('$thrown');
        }
        expect(errors, isEmpty, reason: reports.join('\n---\n'));
        expect(
          find.byKey(const Key('leaderboards.week.label')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('leaderboards.week.current')),
          findsOneWidget,
        );
      });
    }
  });
}
