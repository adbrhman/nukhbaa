// NK420e_01
/// Script 420e: the weeks' record, on its own and from the Week tab.
///
/// `GET /weeks` is served by the leaderboards harness over the real
/// `LeaderboardsApi`. The record lists every crowned week newest first (the
/// order the server happens to send them in changes nothing), shows the
/// range, the champion's name, points and accuracy, says so when no week was
/// crowned, shows an error that a retry clears, and fits a 360px phone at
/// text x2. The Week tab carries a crown that opens it, while the
/// celebration runs and after it; the month tab has none and never asks for
/// the weeks.
///
/// The Week tab reads the clock, so the celebration ends are placed relative
/// to "now" (ten hours ahead, one hour behind).
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/ui/app_error_state.dart';
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/features/fixture_prediction/current_month_fixtures_providers.dart';
import 'package:mobile/features/leaderboards/leaderboards_screen.dart';
import 'package:mobile/features/leaderboards/week_champions_record_screen.dart';
import 'package:mobile/features/leaderboards/week_keys.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/leaderboards_harness.dart';

const String _older = '2026-11-09';
const String _newer = '2026-11-23';

Map<String, Object?> _row(
  String week, {
  String user = 'u-9',
  String name = 'Champ',
  int points = 99,
  int exact = 5,
  int decided = 50,
  String until = '2026-12-31T00:00:00.000Z',
}) => <String, Object?>{
  'week': week,
  'user_id': user,
  'display_name': name,
  'points': points,
  'exact_count': exact,
  'decided_count': decided,
  'crowned_at': '2026-12-01T00:00:00.000Z',
  'celebrate_until': until,
};

http.Response _weeks(List<Map<String, Object?>> champions) =>
    okJsonObject(<String, Object?>{
      'schema_version': 1,
      'champions': champions,
      'podium': <Map<String, Object?>>[],
    });

Widget _app(
  LeaderboardsHarness harness,
  Widget home, {
  Locale locale = const Locale('en'),
  double textScale = 1,
  List<Override> extra = const <Override>[],
}) => ProviderScope(
  overrides: [...harness.overrides, ...extra],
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
    home: home,
  ),
);

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<LeaderboardsHarness> _openRecord(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) handler, {
  Locale locale = const Locale('en'),
  double textScale = 1,
}) async {
  final LeaderboardsHarness harness = buildLeaderboardsHarness(handler);
  addTearDown(harness.dispose);
  _tall(tester);
  await tester.pumpWidget(
    _app(
      harness,
      const WeekChampionsRecordScreen(),
      locale: locale,
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

Future<LeaderboardsHarness> _openBoard(
  WidgetTester tester, {
  required List<Map<String, Object?>> champions,
  bool refuseWeeks = false,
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
    if (path == '/weeks') {
      if (refuseWeeks) return http.Response('not found', 404);
      return _weeks(champions);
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
  _tall(tester);
  await tester.pumpWidget(
    _app(
      harness,
      const LeaderboardsScreen(userId: 'u-me'),
      textScale: textScale,
      extra: <Override>[
        activeSeasonsProvider.overrideWith(
          (ref) async => <ActiveSeasonDto>[season],
        ),
        // Never answers: the season stays visible.
        currentMonthFixturesProvider.overrideWith(
          (ref) => Completer<List<CurrentMonthFixtureItemDto>>().future,
        ),
      ],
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

String _ended() =>
    DateTime.now().toUtc().subtract(const Duration(hours: 1)).toIso8601String();

String _running() =>
    DateTime.now().toUtc().add(const Duration(hours: 10)).toIso8601String();

void main() {
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
  final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));

  group('the weeks record', () {
    testWidgets('lists every crowned week, newest first', (tester) async {
      final LeaderboardsHarness harness = await _openRecord(
        tester,
        (request) async => _weeks(<Map<String, Object?>>[
          _row(_older, user: 'u-1', name: 'Old Champ', points: 40),
          _row(_newer, user: 'u-2', name: 'New Champ', points: 99),
        ]),
      );
      expect(_text(tester, 'weeks.record.title'), en.weekChampionsRecordTitle);
      expect(
        find.byKey(const Key('weeks.record.week.$_newer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('weeks.record.week.$_older')),
        findsOneWidget,
      );
      expect(
        tester
            .getTopLeft(find.byKey(const Key('weeks.record.week.$_newer')))
            .dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const Key('weeks.record.week.$_older')))
              .dy,
        ),
      );
      expect(_text(tester, 'weeks.record.name.$_newer'), 'New Champ');
      expect(
        _text(tester, 'weeks.record.range.$_newer'),
        en.weekChampionCongratsLine(WeekKeys.rangeLabel(_newer, 'en')),
      );
      expect(
        _text(tester, 'weeks.record.stats.$_newer'),
        '${en.pointsAbbreviated(99)} \u00b7 ${en.boardAccuracyIs(10)}',
      );
      expect(
        find.byKey(const Key('weeks.record.champion.$_older.u-1')),
        findsOneWidget,
      );
      expect(_askedForWeeks(harness), isTrue);
    });

    testWidgets('a week with nothing decided shows the points alone', (
      tester,
    ) async {
      await _openRecord(
        tester,
        (request) async =>
            _weeks(<Map<String, Object?>>[_row(_newer, exact: 0, decided: 0)]),
      );
      expect(
        _text(tester, 'weeks.record.stats.$_newer'),
        en.pointsAbbreviated(99),
      );
    });

    testWidgets('says so when no week has been crowned', (tester) async {
      await _openRecord(
        tester,
        (request) async => _weeks(<Map<String, Object?>>[]),
      );
      expect(_text(tester, 'weeks.record.empty'), en.weekChampionsRecordEmpty);
      expect(find.byKey(const Key('weeks.record.error')), findsNothing);
    });

    testWidgets('a refusal shows the error and a retry reads the list again', (
      tester,
    ) async {
      int asked = 0;
      await _openRecord(tester, (request) async {
        asked++;
        if (asked == 1) return http.Response('not found', 404);
        return _weeks(<Map<String, Object?>>[_row(_newer)]);
      });
      expect(find.byKey(const Key('weeks.record.error')), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AppErrorState),
          matching: find.text(en.retry),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weeks.record.error')), findsNothing);
      expect(
        find.byKey(const Key('weeks.record.week.$_newer')),
        findsOneWidget,
      );
    });

    testWidgets('reads in Arabic', (tester) async {
      await _openRecord(
        tester,
        (request) async =>
            _weeks(<Map<String, Object?>>[_row(_newer, name: 'Champ')]),
        locale: const Locale('ar'),
      );
      expect(_text(tester, 'weeks.record.title'), ar.weekChampionsRecordTitle);
      expect(
        _text(tester, 'weeks.record.range.$_newer'),
        ar.weekChampionCongratsLine(WeekKeys.rangeLabel(_newer, 'ar')),
      );
    });

    testWidgets('fits a 360px phone at text x2', (tester) async {
      await _openRecord(
        tester,
        (request) async => _weeks(<Map<String, Object?>>[
          _row(
            _newer,
            name: 'A champion whose display name is very long indeed',
          ),
          _row(_older, user: 'u-1', name: 'Second'),
        ]),
        textScale: 2,
      );
      expect(
        find.byKey(const Key('weeks.record.week.$_older')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the weeks record from the Week tab', () {
    testWidgets('a crown on the Week tab opens it once a week is crowned', (
      tester,
    ) async {
      await _openBoard(
        tester,
        champions: <Map<String, Object?>>[_row(_newer, until: _ended())],
      );
      await _openWeekTab(tester);
      expect(
        find.byKey(const Key('leaderboards.weeks.record')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('leaderboards.weeks.record')));
      await tester.pumpAndSettle();
      expect(_text(tester, 'weeks.record.title'), en.weekChampionsRecordTitle);
      expect(
        find.byKey(const Key('weeks.record.week.$_newer')),
        findsOneWidget,
      );
    });

    testWidgets('the crown is there while the celebration runs too', (
      tester,
    ) async {
      await _openBoard(
        tester,
        champions: <Map<String, Object?>>[_row(_newer, until: _running())],
      );
      await _openWeekTab(tester);
      expect(
        find.byKey(const Key('leaderboards.weekChampion.spotlight')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('leaderboards.weeks.record')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('weeks.record.week.$_newer')),
        findsOneWidget,
      );
    });

    testWidgets('no crown before any week is crowned', (tester) async {
      await _openBoard(tester, champions: <Map<String, Object?>>[]);
      await _openWeekTab(tester);
      expect(find.byKey(const Key('leaderboards.weeks.record')), findsNothing);
      expect(
        find.byKey(const Key('leaderboards.week.item.u-1')),
        findsOneWidget,
      );
    });

    testWidgets('a refused list leaves the tab alone, with no crown', (
      tester,
    ) async {
      await _openBoard(
        tester,
        champions: <Map<String, Object?>>[],
        refuseWeeks: true,
      );
      await _openWeekTab(tester);
      expect(find.byKey(const Key('leaderboards.weeks.record')), findsNothing);
      expect(find.byKey(const Key('leaderboards.error')), findsNothing);
    });

    testWidgets('the month tab has no weeks crown and never asks for weeks', (
      tester,
    ) async {
      final LeaderboardsHarness harness = await _openBoard(
        tester,
        champions: <Map<String, Object?>>[_row(_newer, until: _ended())],
      );
      expect(find.byKey(const Key('leaderboards.weeks.record')), findsNothing);
      expect(_askedForWeeks(harness), isFalse);
    });

    testWidgets('fits a 360px phone at text x2 with the crown', (tester) async {
      await _openBoard(
        tester,
        champions: <Map<String, Object?>>[_row(_newer, until: _ended())],
        textScale: 2,
      );
      await _openWeekTab(tester);
      expect(
        find.byKey(const Key('leaderboards.weeks.record')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
