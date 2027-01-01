/// The history list is ordered by kickoff, not by when each call was sent.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/history/prediction_history_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/prediction_harness.dart';

/// In the server's order (newest submission first), unrelated to kickoffs.
/// Years far from today keep "upcoming" and "completed" stable.
const Map<String, String?> _kickoffs = <String, String?>{
  'late': '2099-03-01T18:00:00.000Z',
  'old': '2020-01-01T18:00:00.000Z',
  'unknown': null,
  'soon': '2099-01-01T18:00:00.000Z',
  'recent': '2020-05-01T18:00:00.000Z',
};

List<String> _shownOrder(WidgetTester tester) {
  final List<(double, String)> rows = <(double, String)>[
    for (final String name in _kickoffs.keys)
      if (find.byKey(Key('history.item.fp-$name')).evaluate().isNotEmpty)
        (tester.getTopLeft(find.byKey(Key('history.item.fp-$name'))).dy, name),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return <String>[for (final row in rows) row.$2];
}

void main() {
  testWidgets('orders the predictions by kickoff under every filter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final harness = buildPredictionHarness((request) async {
      final path = request.url.path;
      if (path == '/me/fixture-predictions') {
        return okJsonList([
          for (final String name in _kickoffs.keys)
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
      }
      if (path == '/seasons/s-1/fixtures') {
        return okJsonList([
          for (final MapEntry<String, String?> entry in _kickoffs.entries)
            if (entry.value != null)
              SeasonFixtureCardDto(
                seasonId: 's-1',
                fixtureId: 'f-${entry.key}',
                homeTeam: 'Al Hilal',
                awayTeam: 'Al Nassr',
                kickoffAt: entry.value!,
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

    expect(_shownOrder(tester), <String>[
      'late',
      'soon',
      'recent',
      'old',
      'unknown',
    ]);

    await tester.tap(find.byKey(const Key('history.filter.1')));
    await tester.pumpAndSettle();
    expect(_shownOrder(tester), <String>['soon', 'late']);

    await tester.tap(find.byKey(const Key('history.filter.2')));
    await tester.pumpAndSettle();
    expect(_shownOrder(tester), <String>['recent', 'old']);
  });
}
