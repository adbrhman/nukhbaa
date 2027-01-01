/// "My predictions" draws a team's crest by the same identity as the home
/// page: the fixture's team id, then the catalog's name for that id.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/crests/club_crests.dart';
import 'package:mobile/features/history/prediction_history_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/prediction_harness.dart';
import '../../support/team_marks.dart';

const String _uploadedTeam = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
const String _catalogTeam = '6ba7b810-9dad-41d1-80b4-00c04fd430c8';

void main() {
  testWidgets('a team keeps its crest in the history list', (tester) async {
    final ClubCrests crests = await crestsHoldingTeams(
      <String>[_uploadedTeam],
      slugs: <String>['arsenal'],
    );
    addTearDown(crests.dispose);

    final harness = buildPredictionHarness((request) async {
      switch (request.url.path) {
        case '/me/fixture-predictions':
          return okJsonList([
            const FixturePredictionDto(
              id: 'fp-1',
              participantId: 'part-1',
              fixtureId: 'f-1',
              submittedAt: '2019-01-01T10:00:00.000Z',
              homeGoals: 1,
              awayGoals: 0,
              seasonId: 's-1',
            ).toJson(),
          ]);
        case '/seasons/s-1/fixtures':
          return okJsonList([
            const SeasonFixtureCardDto(
              seasonId: 's-1',
              fixtureId: 'f-1',
              homeTeam: 'Zed United',
              awayTeam: 'Quux Town',
              kickoffAt: '2099-01-01T18:00:00.000Z',
              homeTeamId: _uploadedTeam,
              awayTeamId: _catalogTeam,
            ).toJson(),
          ]);
        case '/teams':
          return okJsonList([
            const TeamDto(
              id: _catalogTeam,
              name: 'Arsenal',
              shortName: null,
              crestUrl: null,
            ).toJson(),
          ]);
      }
      return okJsonList(<Object>[]);
    });
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) =>
              ClubCrestScope(crests: crests, child: child!),
          home: const PredictionHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The crest the owner uploaded for this team, found by its id.
    expect(
      find.byKey(const ValueKey<String>('teamLogo.crest.team:$_uploadedTeam')),
      findsOneWidget,
    );
    // The club crest of the catalog's name for the other id.
    expect(
      find.byKey(const ValueKey<String>('teamLogo.crest.arsenal')),
      findsOneWidget,
    );
  });
}
