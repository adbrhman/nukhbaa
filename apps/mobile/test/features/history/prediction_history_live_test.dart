/// "My predictions" puts a match in play first and draws its running score.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/history/prediction_history_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/prediction_harness.dart';

const Key _live = Key('history.item.fp-live');
const Key _next = Key('history.item.fp-next');
const Key _score = Key('history.live.fp-live');

Future<void> _pump(WidgetTester tester, {required bool ended}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  // Half an hour in: far from both ends of the live window.
  final String started = DateTime.now()
      .toUtc()
      .subtract(const Duration(minutes: 30))
      .toIso8601String();

  final harness = buildPredictionHarness((request) async {
    switch (request.url.path) {
      case '/me/fixture-predictions':
        return okJsonList([
          for (final String name in <String>['next', 'live'])
            FixturePredictionDto(
              id: 'fp-$name',
              participantId: 'part-1',
              fixtureId: 'f-$name',
              submittedAt: '2019-01-01T10:00:00.000Z',
              homeGoals: 1,
              awayGoals: 0,
              seasonId: 's-1',
            ).toJson(),
        ]);
      case '/feed/current-month-fixtures':
        return okJsonList([
          CurrentMonthFixtureItemDto(
            competitionId: 'c-1',
            competitionName: 'League',
            seasonLabel: 'Month',
            fixture: SeasonFixtureCardDto(
              seasonId: 's-1',
              fixtureId: 'f-live',
              homeTeam: 'Al Hilal',
              awayTeam: 'Al Nassr',
              kickoffAt: started,
            ),
            liveHomeGoals: 2,
            liveAwayGoals: 1,
            liveFinished: ended,
          ).toJson(),
        ]);
      case '/seasons/s-1/fixtures':
        return okJsonList([
          const SeasonFixtureCardDto(
            seasonId: 's-1',
            fixtureId: 'f-next',
            homeTeam: 'Al Ahli',
            awayTeam: 'Al Ittihad',
            kickoffAt: '2099-01-01T18:00:00.000Z',
          ).toJson(),
        ]);
    }
    return okJsonList(<Object>[]);
  });
  addTearDown(harness.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      child: const MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: PredictionHistoryScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _top(WidgetTester tester, Key key) =>
    tester.getTopLeft(find.byKey(key)).dy;

void main() {
  testWidgets('a match in play leads and shows its score', (tester) async {
    await _pump(tester, ended: false);

    // "All" is newest kickoff first, yet the live one leads.
    expect(_top(tester, _live), lessThan(_top(tester, _next)));
    expect(find.byKey(_score), findsOneWidget);

    await tester.tap(find.byKey(const Key('history.filter.2')));
    await tester.pumpAndSettle();
    expect(find.byKey(_live), findsNothing);
  });

  testWidgets('a match the feed says ended is no longer upcoming', (
    tester,
  ) async {
    await _pump(tester, ended: true);
    expect(find.byKey(_score), findsNothing);

    await tester.tap(find.byKey(const Key('history.filter.1')));
    await tester.pumpAndSettle();
    expect(find.byKey(_live), findsNothing);
    expect(find.byKey(_next), findsOneWidget);
  });
}
