// NK419c_02
/// Script 419c: the week's board and the bar that walks between weeks.
///
/// The bar is opened on its own (the range it prints, the moves it reports,
/// the stops at the first and the current week, a 360px phone at text x2),
/// and the board over the real `LeaderboardsApi` served by the leaderboards
/// harness: the rows as the server ranked them, a week with no results, and a
/// refusal that can be retried.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/widgets/week_standings_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/leaderboards_harness.dart';

const String _p = 'leaderboards.week';

Future<void> _pumpBar(
  WidgetTester tester, {
  required String week,
  required ValueChanged<String> onSelected,
  String current = '2026-11-30',
  String first = '2026-11-02',
  Locale locale = const Locale('en'),
  Size size = const Size(800, 1200),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(8),
          child: WeekNavigator(
            week: week,
            currentWeek: current,
            firstWeek: first,
            onSelected: onSelected,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String? _label(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('$_p.label'))).data;

VoidCallback? _onPressed(WidgetTester tester, String key) =>
    tester.widget<IconButton>(find.byKey(Key(key))).onPressed;

Map<String, Object?> _entry(String id, int rank, int points) =>
    <String, Object?>{
      'rank': rank,
      'user_id': id,
      'display_name': 'Player $id',
      'points': points,
      'exact_count': 2,
      'outcome_count': 1,
      'decided_count': 4,
      'fixtures_scored': 4,
    };

http.Response _board(List<Map<String, Object?>> entries) =>
    okJsonObject(<String, Object?>{
      'schema_version': 1,
      'week': '2026-11-23',
      'starts_at': '2026-11-22T21:00:00.000Z',
      'ends_at': '2026-11-29T21:00:00.000Z',
      'is_over': true,
      'entries': entries,
    });

http.Response _noChampions() => okJsonObject(<String, Object?>{
  'schema_version': 1,
  'champions': <Map<String, Object?>>[],
});

Future<LeaderboardsHarness> _pumpBoard(
  WidgetTester tester,
  Future<http.Response> Function(http.Request request) onWeek,
) async {
  final LeaderboardsHarness harness = buildLeaderboardsHarness((
    http.Request request,
  ) async {
    if (request.url.path == '/champions') return _noChampions();
    if (request.url.path == '/weeks/2026-11-23') return onWeek(request);
    return http.Response('not found', 404);
  });
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const Scaffold(
          body: WeekStandingsBoard(
            week: '2026-11-23',
            keyPrefix: _p,
            myUserId: 'u-2',
            showHeader: true,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

void main() {
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));

  group('the week bar', () {
    testWidgets('prints the Monday and the Sunday that ends the week', (
      tester,
    ) async {
      await _pumpBar(tester, week: '2026-11-30', onSelected: (_) {});
      expect(_label(tester), '30 November \u2013 6 December');
    });

    testWidgets('prints the same range in Arabic', (tester) async {
      await _pumpBar(
        tester,
        week: '2026-11-30',
        locale: const Locale('ar'),
        onSelected: (_) {},
      );
      final String label = _label(tester)!;
      expect(label, contains('نوفمبر'));
      expect(label, contains('ديسمبر'));
    });

    testWidgets('a week that crosses the year prints both months', (
      tester,
    ) async {
      await _pumpBar(
        tester,
        week: '2026-12-28',
        current: '2026-12-28',
        onSelected: (_) {},
      );
      expect(_label(tester), '28 December \u2013 3 January');
    });

    testWidgets('previous and next report the Monday on each side', (
      tester,
    ) async {
      final List<String> moves = <String>[];
      await _pumpBar(tester, week: '2026-11-16', onSelected: moves.add);

      await tester.tap(find.byKey(const Key('$_p.previous')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('$_p.next')));
      await tester.pump();

      expect(moves, <String>['2026-11-09', '2026-11-23']);
    });

    testWidgets('it cannot go before the first week', (tester) async {
      final List<String> moves = <String>[];
      await _pumpBar(tester, week: '2026-11-02', onSelected: moves.add);

      expect(_onPressed(tester, '$_p.previous'), isNull);
      expect(_onPressed(tester, '$_p.next'), isNotNull);
      await tester.tap(find.byKey(const Key('$_p.previous')));
      await tester.pump();
      expect(moves, isEmpty);
    });

    testWidgets('it cannot go past the current week, and says it is the one', (
      tester,
    ) async {
      final List<String> moves = <String>[];
      await _pumpBar(tester, week: '2026-11-30', onSelected: moves.add);

      expect(_onPressed(tester, '$_p.next'), isNull);
      expect(_onPressed(tester, '$_p.previous'), isNotNull);
      expect(find.byKey(const Key('$_p.current')), findsNothing);
      await tester.tap(find.byKey(const Key('$_p.next')));
      await tester.pump();
      expect(moves, isEmpty);
    });

    testWidgets('away from the current week one tap brings it back', (
      tester,
    ) async {
      final List<String> moves = <String>[];
      await _pumpBar(tester, week: '2026-11-09', onSelected: moves.add);

      expect(find.text(en.leaderboardWeekThis), findsOneWidget);
      await tester.tap(find.byKey(const Key('$_p.current')));
      await tester.pump();
      expect(moves, <String>['2026-11-30']);
    });

    testWidgets('the buttons are named for screen readers', (tester) async {
      await _pumpBar(tester, week: '2026-11-16', onSelected: (_) {});
      expect(find.byTooltip(en.leaderboardWeekPrevious), findsOneWidget);
      expect(find.byTooltip(en.leaderboardWeekNext), findsOneWidget);
    });

    testWidgets('a key that is not a Monday offers no move', (tester) async {
      await _pumpBar(tester, week: '2026-12-01', onSelected: (_) {});
      expect(_label(tester), '2026-12-01');
      expect(_onPressed(tester, '$_p.previous'), isNull);
      expect(_onPressed(tester, '$_p.next'), isNull);
    });

    for (final Locale locale in <Locale>[
      const Locale('ar'),
      const Locale('en'),
    ]) {
      testWidgets('fits a 360px phone at text x2 (${locale.languageCode})', (
        tester,
      ) async {
        await _pumpBar(
          tester,
          week: '2026-11-09',
          locale: locale,
          size: const Size(360, 800),
          textScale: 2,
          onSelected: (_) {},
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('$_p.label')), findsOneWidget);
        expect(find.byKey(const Key('$_p.current')), findsOneWidget);
      });
    }
  });

  group('the week board', () {
    testWidgets('shows the rows as the server ranked them', (tester) async {
      final LeaderboardsHarness harness = await _pumpBoard(
        tester,
        (_) async => _board(<Map<String, Object?>>[
          _entry('u-1', 1, 12),
          _entry('u-2', 2, 9),
          _entry('u-3', 3, 4),
        ]),
      );

      expect(find.byKey(const Key('$_p.item.u-1')), findsOneWidget);
      expect(find.byKey(const Key('$_p.item.u-2')), findsOneWidget);
      expect(find.byKey(const Key('$_p.item.u-3')), findsOneWidget);
      expect(
        harness.captured
            .where((c) => c.request.url.path == '/weeks/2026-11-23')
            .length,
        1,
      );
    });

    testWidgets('a week nobody has scored in is an empty board, not an error', (
      tester,
    ) async {
      await _pumpBoard(tester, (_) async => _board(<Map<String, Object?>>[]));

      expect(find.byKey(const Key('browse.error')), findsNothing);
      expect(find.text(en.leaderboardWeekEmpty), findsOneWidget);
    });

    testWidgets('a refusal shows the error and a retry reads the week again', (
      tester,
    ) async {
      int calls = 0;
      final LeaderboardsHarness harness = await _pumpBoard(tester, (_) async {
        calls++;
        if (calls == 1) {
          return errorEnvelope(400, 'week.not_started', 'not started');
        }
        return _board(<Map<String, Object?>>[_entry('u-1', 1, 12)]);
      });

      expect(find.byKey(const Key('browse.error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('browse.error.retry')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('browse.error')), findsNothing);
      expect(find.byKey(const Key('$_p.item.u-1')), findsOneWidget);
      expect(
        harness.captured
            .where((c) => c.request.url.path == '/weeks/2026-11-23')
            .length,
        2,
      );
    });
  });
}
