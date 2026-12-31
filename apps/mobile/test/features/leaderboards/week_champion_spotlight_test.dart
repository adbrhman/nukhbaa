// NK420c2_02
/// Script 420c2: the week champion's celebration, opened on its own.
///
/// What it prints in both languages (the title, the name, the points, the
/// accuracy, the congratulations with the week's range), the podium under
/// it, the fold into a strip, the picture (fetched through the real
/// `LeaderboardsApi` served by the leaderboards harness, and the letter
/// when there is none), and a 360px phone at text x2.
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/design/app_motion.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/week_keys.dart';
import 'package:mobile/features/leaderboards/widgets/week_champion_spotlight.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/leaderboards_harness.dart';

const String _p = 'leaderboards.weekChampion';

/// A 1x1 transparent PNG.
final List<int> _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

WeekChampionDto _champion({String name = 'Abdulrahman', String? photoUrl}) =>
    WeekChampionDto(
      week: '2026-11-23',
      userId: 'u-1',
      displayName: name,
      points: 126,
      exactCount: 21,
      decidedCount: 210,
      crownedAt: '2026-11-30T00:00:00.000Z',
      celebrateUntil: '2026-12-01T21:00:00.000Z',
      photoUrl: photoUrl,
    );

const List<WeekPodiumDto> _podium = <WeekPodiumDto>[
  WeekPodiumDto(
    week: '2026-11-23',
    place: 2,
    userId: 'u-2',
    displayName: 'Sara',
    points: 96,
    exactCount: 12,
    decidedCount: 200,
  ),
  WeekPodiumDto(
    week: '2026-11-23',
    place: 3,
    userId: 'u-3',
    displayName: 'Omar',
    points: 90,
    exactCount: 0,
    decidedCount: 0,
  ),
];

Future<void> _pump(
  WidgetTester tester, {
  required WeekChampionDto champion,
  List<WeekPodiumDto> podium = const <WeekPodiumDto>[],
  Locale locale = const Locale('en'),
  Size size = const Size(800, 1200),
  double textScale = 1,
  bool lessMotion = false,
  LeaderboardsHarness? harness,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness?.overrides ?? const [],
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: lessMotion,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: WeekChampionSpotlight(
              champion: champion,
              podium: podium,
              keyPrefix: _p,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

void main() {
  final AppLocalizations en = lookupAppLocalizations(const Locale('en'));
  final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));

  group('the week champion celebration', () {
    testWidgets('reads in English: title, name, figures and range', (
      tester,
    ) async {
      await _pump(tester, champion: _champion());
      expect(_text(tester, '$_p.title'), en.weekChampionTitle);
      expect(_text(tester, '$_p.name'), 'Abdulrahman');
      expect(_text(tester, '$_p.points'), '126');
      expect(_text(tester, '$_p.accuracy'), '10%');
      expect(
        _text(tester, '$_p.range'),
        en.weekChampionCongratsLine('23 November \u2013 29 November'),
      );
      expect(find.text(en.championCongrats), findsOneWidget);
    });

    testWidgets('reads in Arabic with the range in Arabic', (tester) async {
      await _pump(tester, champion: _champion(), locale: const Locale('ar'));
      expect(_text(tester, '$_p.title'), ar.weekChampionTitle);
      expect(
        _text(tester, '$_p.range'),
        ar.weekChampionCongratsLine(WeekKeys.rangeLabel('2026-11-23', 'ar')),
      );
      expect(find.text(ar.championCongrats), findsOneWidget);
    });

    testWidgets('shows second and third place when the week has them', (
      tester,
    ) async {
      await _pump(tester, champion: _champion(), podium: _podium);
      expect(find.byKey(const Key('$_p.podium')), findsOneWidget);
      expect(_text(tester, '$_p.podium.2.name'), 'Sara');
      expect(_text(tester, '$_p.podium.3.name'), 'Omar');
      expect(_text(tester, '$_p.podium.2.points'), en.boardPoints(96));
      expect(find.text(en.boardAccuracyIs(6)), findsOneWidget);
      // Omar decided nothing: no accuracy line for him, only Sara's.
      expect(find.textContaining(RegExp(r'Accuracy \d+%')), findsOneWidget);
    });

    testWidgets('has no podium row before the places are fixed', (
      tester,
    ) async {
      await _pump(tester, champion: _champion());
      expect(find.byKey(const Key('$_p.podium')), findsNothing);
    });

    testWidgets('folds into a one-line strip and opens again', (tester) async {
      await _pump(tester, champion: _champion(), podium: _podium);
      expect(find.byKey(const Key('$_p.name')), findsOneWidget);
      await tester.tap(find.byKey(const Key('$_p.toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('$_p.name')), findsNothing);
      expect(find.byKey(const Key('$_p.podium')), findsNothing);
      expect(
        _text(tester, '$_p.strip'),
        '${en.weekChampionTitle}: Abdulrahman',
      );
      await tester.tap(find.byKey(const Key('$_p.toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('$_p.name')), findsOneWidget);
      expect(find.byKey(const Key('$_p.podium')), findsOneWidget);
    });

    testWidgets('the fold animates its size', (tester) async {
      await _pump(tester, champion: _champion());
      final AnimatedSize size = tester.widget<AnimatedSize>(
        find.descendant(
          of: find.byType(WeekChampionSpotlight),
          matching: find.byType(AnimatedSize),
        ),
      );
      expect(size.duration, AppMotion.expand);
    });

    testWidgets('less motion folds and opens at once', (tester) async {
      await _pump(tester, champion: _champion(), lessMotion: true);
      expect(find.byKey(const Key('$_p.name')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WeekChampionSpotlight),
          matching: find.byType(AnimatedSize),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('$_p.toggle')));
      await tester.pump();
      expect(find.byKey(const Key('$_p.name')), findsNothing);
      await tester.tap(find.byKey(const Key('$_p.toggle')));
      await tester.pump();
      expect(find.byKey(const Key('$_p.name')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('starts folded on a short screen', (tester) async {
      await _pump(tester, champion: _champion(), size: const Size(800, 500));
      expect(find.byKey(const Key('$_p.strip')), findsOneWidget);
      expect(find.byKey(const Key('$_p.name')), findsNothing);
    });

    testWidgets('draws the first letter when there is no picture', (
      tester,
    ) async {
      await _pump(tester, champion: _champion());
      expect(
        find.descendant(
          of: find.byKey(const Key('$_p.photo')),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('$_p.photo')),
          matching: find.text('A'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('fetches the picture through the real API', (tester) async {
      final LeaderboardsHarness harness = buildLeaderboardsHarness((
        http.Request request,
      ) async {
        if (request.url.path == '/weeks/2026-11-23/photos/u-1') {
          return http.Response.bytes(
            _png,
            200,
            headers: const {'content-type': 'image/png'},
          );
        }
        return http.Response('not found', 404);
      });
      addTearDown(harness.dispose);
      await _pump(
        tester,
        champion: _champion(photoUrl: '/weeks/2026-11-23/photos/u-1'),
        harness: harness,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('$_p.photo')),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      // Leave the tree so the picture's keep-alive timer is cancelled.
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('fits a 360px phone at text x2 with long names', (
      tester,
    ) async {
      await _pump(
        tester,
        champion: _champion(name: 'Abdulrahman Mohammed Al-Qahtani'),
        podium: _podium,
        size: const Size(360, 1400),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      // Both figures are drawn (they fold onto two lines, none is dropped),
      // and the podium under them is built.
      expect(find.byKey(const Key('$_p.points')), findsOneWidget);
      expect(find.byKey(const Key('$_p.accuracy')), findsOneWidget);
      expect(find.byKey(const Key('$_p.podium.3.name')), findsOneWidget);
    });
  });
}
