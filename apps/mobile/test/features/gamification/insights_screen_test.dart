/// Widget tests for [InsightsScreen] over the real [AuthApi] and
/// [ApiTransport], with only the socket faked ([buildAuthHarness]). The page
/// asks `GET /me/insights` and draws what came back.
// NKrdm06b: the month card's share button.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/gamification/insights_screen.dart';
import 'package:mobile/features/gamification/insights_share.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

http.Response _okJson(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json'},
);

Map<String, Object?> _week(String start, int decided, int? percent) =>
    <String, Object?>{
      'week_start': start,
      'decided': decided,
      'correct': 0,
      'exact': 0,
      'percent': percent,
    };

/// A month with [decided] matches; an older week keeps the page non-empty.
Map<String, Object?> _month(int decided) => <String, Object?>{
  'schema_version': 1,
  'month': {
    'decided': decided,
    'correct': decided,
    'exact': 0,
    'percent': decided == 0 ? null : 100,
  },
  'community_percent': 58,
  'leagues': <Object?>[],
  'longest_correct_run': 2,
  'weeks': <Object?>[_week('2026-09-21', 2, 50)],
};

Future<void> _pump(
  WidgetTester tester,
  Map<String, Object?> body, {
  double pixelRatio = 1,
}) async {
  final harness = buildAuthHarness((request) async {
    if (request.url.path == '/me/insights') return _okJson(body);
    return http.Response('not found', 404);
  }, seedToken: 'jwt');
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = pixelRatio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const InsightsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data ?? '';

void main() {
  final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));

  testWidgets('draws the month, the recap and the patterns', (tester) async {
    await _pump(tester, <String, Object?>{
      'schema_version': 1,
      'month': {'decided': 4, 'correct': 3, 'exact': 1, 'percent': 75},
      'community_percent': 58,
      'leagues': <Object?>[],
      'best_league': 'L1',
      'longest_correct_run': 3,
      'weeks': <Object?>[
        for (var i = 0; i < 8; i++) _week('2026-08-0$i', i, i == 0 ? null : 50),
      ],
      'last_week': {
        'week_start': '2026-09-14',
        'decided': 2,
        'correct': 2,
        'exact': 1,
        'percent': 100,
        'points': 4,
        'best': {
          'home_team': 'Al Hilal',
          'away_team': 'Al Nassr',
          'points': 3,
          'exact': true,
        },
      },
    });

    expect(_textOf(tester, 'insights.month.percent'), '75%');
    expect(_textOf(tester, 'insights.month.line'), ar.insightsMonthLine(3, 4));
    expect(_textOf(tester, 'insights.community'), ar.insightsCommunity(58));
    expect(_textOf(tester, 'insights.lastWeek'), ar.insightsLastWeek(2, 2, 4));
    expect(
      _textOf(tester, 'insights.best'),
      // In Arabic, as on every other screen (audit L-07).
      ar.insightsBestPrediction('الهلال', 'النصر', 3),
    );
    expect(_textOf(tester, 'insights.bestLeague'), ar.insightsBestLeague('L1'));
    expect(find.byKey(const Key('insights.worstLeague')), findsNothing);
    expect(find.byKey(const Key('insights.weeks')), findsOneWidget);
  });

  testWidgets('a player with nothing decided sees the empty line', (
    tester,
  ) async {
    await _pump(tester, <String, Object?>{
      'schema_version': 1,
      'month': {'decided': 0, 'correct': 0, 'exact': 0, 'percent': null},
      'leagues': <Object?>[],
      'longest_correct_run': 0,
      'weeks': <Object?>[_week('2026-09-21', 0, null)],
    });

    expect(
      find.descendant(
        of: find.byKey(const Key('insights.empty')),
        matching: find.text(ar.insightsEmpty),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the month card opens the share card', (tester) async {
    await _pump(tester, _month(4));

    await tester.tap(find.byKey(const Key('insights.share')));
    await tester.pumpAndSettle();

    expect(find.byType(InsightsShareCard), findsOneWidget);
    expect(_textOf(tester, 'insightsShare.percent'), '100%');
  });

  testWidgets('a month with nothing decided offers no share', (tester) async {
    await _pump(tester, _month(0));

    expect(find.byKey(const Key('insights.month.percent')), findsOneWidget);
    expect(find.byKey(const Key('insights.share')), findsNothing);
  });

  testWidgets('the share button fits large text on a narrow phone', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // 1080 px at 3x is a 360 px wide phone.
    await _pump(tester, _month(4), pixelRatio: 3);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('insights.share')), findsOneWidget);
  });

  test('a missing percent shows a dash, not zero', () {
    expect(percentText(null), '-');
    expect(percentText(0), '0%');
  });
}
