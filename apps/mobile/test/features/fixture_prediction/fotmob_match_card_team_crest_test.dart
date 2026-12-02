/// A team the owner uploaded a crest for (script 401a2), on the real matches
/// screen fed by a fake server: the fixture gives each team's id, the card
/// resolves it, and the crest the phone holds for that id is drawn -- while
/// the team with no upload keeps its disc.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/crests/club_crests.dart';
import 'package:mobile/features/fixture_prediction/current_month_fixtures_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';
import '../../support/team_marks.dart';

const String _withCrest = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
const String _without = '6ba7b810-9dad-41d1-80b4-00c04fd430c8';

Map<String, Object?> _item() => CurrentMonthFixtureItemDto(
  competitionId: 'c-1',
  competitionName: 'League',
  seasonLabel: '10/2026',
  fixture: SeasonFixtureCardDto(
    seasonId: 's-1',
    fixtureId: 'f-1',
    homeTeam: 'Zed United',
    awayTeam: 'Quux Town',
    kickoffAt: futureIso(),
    homeTeamId: _withCrest,
    awayTeamId: _without,
  ),
  homeWinPercentage: 50,
  awayWinPercentage: 50,
).toJson();

Future<void> _pump(WidgetTester tester, ClubCrests crests) async {
  final harness = buildCurrentMonthFixturesHarness((request) async {
    switch (request.url.path) {
      case '/feed/current-month-fixtures':
        return okJsonList([_item()]);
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
        builder: (context, child) =>
            ClubCrestScope(crests: crests, child: child!),
        home: const CurrentMonthFixturesScreen(),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  testWidgets('a team with an uploaded crest draws it, the other its disc', (
    tester,
  ) async {
    final ClubCrests crests = await crestsHoldingTeams(<String>[_withCrest]);
    addTearDown(crests.dispose);
    await _pump(tester, crests);

    expect(
      find.byKey(const ValueKey<String>('teamLogo.crest.team:$_withCrest')),
      findsWidgets,
    );
    expect(
      find.byKey(const ValueKey<String>('teamLogo.crest.team:$_without')),
      findsNothing,
    );
  });
}
