// NK419b_01
/// Script 419b: the texts of the Week tab and the friends pill, in both
/// languages. The generated localizations are read directly (every key has a
/// text, Arabic and English differ, the friends subtitle keeps the words it
/// had when it was written into the screen), and the real leaderboard tab is
/// opened in each language to see the friends pill and its subtitle come from
/// the localizations instead of the code.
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

const ActiveSeasonDto _october = ActiveSeasonDto(
  competitionId: 'c-1',
  competitionName: 'Monthly',
  seasonId: 's-10',
  seasonLabel: '10/2026',
  startAt: '2026-09-30T21:00:00Z',
  endAt: '2026-10-31T21:00:00Z',
);

Future<void> _open(WidgetTester tester, Locale locale) async {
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
    if (path == '/seasons/s-10/fixture-leaderboard') {
      return okJsonObject(
        const FixtureLeaderboardDto(
          seasonId: 's-10',
          entries: <FixtureLeaderboardEntryDto>[],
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
          (ref) async => const <ActiveSeasonDto>[_october],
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
        home: const LeaderboardsScreen(userId: 'u-me'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

void main() {
  final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));

  group('the Week tab texts', () {
    test('every text exists in both languages and they differ', () {
      final List<(String, String)> pairs = <(String, String)>[
        (ar.leaderboardScopeWeek, en.leaderboardScopeWeek),
        (ar.leaderboardScopeFriends, en.leaderboardScopeFriends),
        (ar.leaderboardSubtitleWeek, en.leaderboardSubtitleWeek),
        (ar.leaderboardSubtitleFriends, en.leaderboardSubtitleFriends),
        (ar.leaderboardWeekEmpty, en.leaderboardWeekEmpty),
        (ar.leaderboardWeekPrevious, en.leaderboardWeekPrevious),
        (ar.leaderboardWeekNext, en.leaderboardWeekNext),
        (ar.leaderboardWeekThis, en.leaderboardWeekThis),
      ];
      for (final (String arabic, String english) in pairs) {
        expect(arabic.trim(), isNotEmpty);
        expect(english.trim(), isNotEmpty);
        expect(arabic, isNot(english));
      }
    });

    test('the pill names are the words the player reads', () {
      expect(ar.leaderboardScopeWeek, 'الأسبوع');
      expect(en.leaderboardScopeWeek, 'Week');
      expect(ar.leaderboardScopeFriends, 'أصدقائي');
      expect(en.leaderboardScopeFriends, 'Friends');
    });

    test('the friends subtitle keeps the words it had in the screen', () {
      expect(ar.leaderboardSubtitleFriends, 'ترتيبك بين أصدقائك بنقاط الشهر');
    });
  });

  group('the friends pill on the real leaderboard tab', () {
    testWidgets('Arabic: the pill and its subtitle', (tester) async {
      await _open(tester, const Locale('ar'));

      expect(
        find.descendant(
          of: find.byKey(const Key('leaderboards.scope.4')),
          matching: find.text('أصدقائي'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('leaderboards.scope.4')));
      await tester.pumpAndSettle();
      expect(
        _text(tester, 'leaderboards.subtitle'),
        ar.leaderboardSubtitleFriends,
      );
    });

    testWidgets('English: the pill and its subtitle', (tester) async {
      await _open(tester, const Locale('en'));

      expect(
        find.descendant(
          of: find.byKey(const Key('leaderboards.scope.4')),
          matching: find.text('Friends'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('leaderboards.scope.4')));
      await tester.pumpAndSettle();
      expect(
        _text(tester, 'leaderboards.subtitle'),
        en.leaderboardSubtitleFriends,
      );
    });
  });
}
