/// The win shares and the league logo through the real matches screen, the
/// real card and a fake server: under five decisive calls no figure shows,
/// only a line that says when they will (one call read as "100%", and
/// zeros as real figures), five or more show the shares; a feed
/// from an older server, with no count, shows the shares as before; and the
/// league shows a trophy beside its name, never its logo (script 266).
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/fixture_prediction/current_month_fixtures_screen.dart';
import 'package:mobile/features/fixture_prediction/widgets/fotmob_match_card.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

Map<String, Object?> _item({int? decisive}) => CurrentMonthFixtureItemDto(
  competitionId: 'c-1',
  competitionName: 'League',
  seasonLabel: '10/2026',
  fixture: SeasonFixtureCardDto(
    seasonId: 's-1',
    fixtureId: 'f-1',
    homeTeam: 'Malaga',
    awayTeam: 'Espanyol',
    kickoffAt: futureIso(),
    leagueName: 'Ligue 1',
    leagueLogoUrl: 'https://logos.example/ligue1.png',
  ),
  homeWinPercentage: 0,
  awayWinPercentage: 100,
  decisivePredictions: decisive,
).toJson();

Future<void> _pump(WidgetTester tester, Map<String, Object?> item) async {
  final harness = buildCurrentMonthFixturesHarness((request) async {
    switch (request.url.path) {
      case '/feed/current-month-fixtures':
        return okJsonList([item]);
      case '/me/fixture-predictions':
      case '/teams':
        return okJsonList(const []);
    }
    return http.Response('not found', 404);
  });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('ar'),
        home: const CurrentMonthFixturesScreen(),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  testWidgets('one decisive call shows no figure', (tester) async {
    await _pump(tester, _item(decisive: 1));

    expect(find.text('100%'), findsNothing);
    expect(find.text('0%'), findsNothing);
    // The line that says when they will (2026-10-19).
    expect(
      find.byKey(const Key('currentMonthFixtures.sharesPending.f-1')),
      findsOneWidget,
    );
    expect(
      find.text('تظهر نسب الجمهور بعد $minShareSample توقعات'),
      findsOneWidget,
    );
  });

  testWidgets('four decisive calls still show no figure', (tester) async {
    await _pump(tester, _item(decisive: minShareSample - 1));

    expect(find.text('100%'), findsNothing);
    expect(find.text('0%'), findsNothing);
    // The line that says when they will (2026-10-19).
    expect(
      find.byKey(const Key('currentMonthFixtures.sharesPending.f-1')),
      findsOneWidget,
    );
    expect(
      find.text('تظهر نسب الجمهور بعد $minShareSample توقعات'),
      findsOneWidget,
    );
  });

  testWidgets('five decisive calls show the shares', (tester) async {
    await _pump(tester, _item(decisive: 5));

    expect(find.text('100%'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('an older feed without a count shows the shares', (tester) async {
    await _pump(tester, _item());

    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('the league is named once, by its header, never a logo', (
    tester,
  ) async {
    await _pump(tester, _item(decisive: 5));

    // Script 266: the leagues' logos are their owners' marks.
    // NKscr07a: the card under the league's header repeats neither the
    // trophy nor the name.
    expect(find.byKey(const Key('competitionMark')), findsNothing);
    expect(find.text('Ligue 1'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (Widget w) => w is Image && w.image is NetworkImage,
      ),
      findsNothing,
    );
  });
}
