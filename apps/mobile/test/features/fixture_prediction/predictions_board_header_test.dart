/// The predictions board's headers and names through the real page and a
/// fake server (scr14): each side has its own line with the recorded result
/// under both, a match without one shows the names alone, and a player's name
/// takes
/// two lines while they fit the row.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/fixture_prediction/widgets/fixture_predictions_board_page.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

const String _longName = 'Abdulrahman Almaghrabi Alyamani';

Map<String, Object?> _prediction(String fixtureId) => FixturePredictionDto(
  id: 'pr-$fixtureId',
  participantId: 'p-0',
  fixtureId: fixtureId,
  submittedAt: '2026-10-27T12:00:00.000Z',
  homeGoals: 2,
  awayGoals: 1,
  isDouble: false,
  displayName: _longName,
).toJson();

final class _Server {
  final String kickoffAt = DateTime.now()
      .toUtc()
      .subtract(const Duration(hours: 3))
      .toIso8601String();

  Map<String, Object?> _item(String id, int number, int? home, int? away) =>
      CurrentMonthFixtureItemDto(
        competitionId: 'c-1',
        competitionName: 'League',
        seasonLabel: '10/2026',
        resultHomeGoals: home,
        resultAwayGoals: away,
        fixture: SeasonFixtureCardDto(
          seasonId: 's-1',
          fixtureId: id,
          homeTeam: 'A Very Long Home Team $number',
          awayTeam: 'A Very Long Away Team $number',
          kickoffAt: kickoffAt,
        ),
      ).toJson();

  Future<http.Response> handle(http.Request request) async {
    final String path = request.url.path;
    final RegExpMatch? fixture = RegExp(
      r'^/seasons/s-1/fixtures/([^/]+)/(predictions|scores|reactions)$',
    ).firstMatch(path);
    if (fixture != null) {
      final String id = fixture.group(1)!;
      switch (fixture.group(2)) {
        case 'predictions':
          return okJsonList([_prediction(id)]);
        case 'scores':
          return okJsonObject(
            FixtureScoresDto(
              fixtureId: id,
              scores: const <ParticipantFixtureScoreDto>[],
            ).toJson(),
          );
        case 'reactions':
          return okJsonObject(
            const PredictionReactionsDto(
              reactions: <PredictionReactionTallyDto>[],
            ).toJson(),
          );
      }
    }
    switch (path) {
      case '/me':
        return okJsonObject(
          const MeResponseDto(
            user: AuthenticatedUserDto(
              userId: 'u-1',
              role: 'user',
              status: 'active',
              displayName: _longName,
            ),
          ).toJson(),
        );
      case '/feed/current-month-fixtures':
        return okJsonList([_item('f-1', 1, 7, 4), _item('f-2', 2, null, null)]);
      case '/me/fixture-predictions':
        return okJsonList([_prediction('f-1')]);
      case '/teams':
        return okJsonList(const []);
    }
    return http.Response('not found', 404);
  }
}

Future<void> _pump(WidgetTester tester, {double textScale = 1}) async {
  // A 360 x 800 phone.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final _Server server = _Server();
  final harness = buildCurrentMonthFixturesHarness(server.handle);
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('ar'),
        home: FixturePredictionsBoardPage(kickoffAt: server.kickoffAt),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Finder _inHeader(String fixtureId, Finder matching) => find.descendant(
  of: find.byKey(Key('fixturePredictions.header.$fixtureId')),
  matching: matching,
);

Text _name(WidgetTester tester) => tester.widget<Text>(
  find.descendant(
    of: find.byKey(const Key('fixturePredictions.row.p-0')),
    matching: find.byType(Text),
  ),
);

double _headersHeight(WidgetTester tester) => tester
    .getSize(find.byKey(const Key('fixturePredictions.pinnedHeaders')))
    .height;

void main() {
  testWidgets('a recorded result shows under its two sides', (tester) async {
    await _pump(tester);

    expect(_inHeader('f-1', find.text('7')), findsOneWidget);
    expect(_inHeader('f-1', find.text('4')), findsOneWidget);
    expect(_inHeader('f-1', find.byType(Text)), findsNWidgets(5));
    final Finder result = find.byKey(
      const Key('fixturePredictions.result.f-1'),
    );
    expect(
      tester.getTopLeft(result).dy,
      greaterThanOrEqualTo(
        tester.getBottomLeft(_inHeader('f-1', find.textContaining('Away'))).dy,
      ),
    );
    // Arabic reads from the right: the home goals sit there, as in the cells.
    expect(
      tester.getCenter(_inHeader('f-1', find.text('7'))).dx,
      greaterThan(tester.getCenter(_inHeader('f-1', find.text('4'))).dx),
    );
    expect(
      find.byKey(const Key('fixturePredictions.result.f-2')),
      findsNothing,
    );
    // No result recorded: the two names alone.
    expect(_inHeader('f-2', find.byType(Text)), findsNWidgets(2));
    expect(_headersHeight(tester), 64);
    expect(_name(tester).maxLines, 2);
  });

  testWidgets('the header is read with its result', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await _pump(tester);

      String label(String id) =>
          tester.getSemantics(_inHeader(id, find.byType(Text)).first).label;
      expect(label('f-1'), contains('النتيجة'));
      expect(label('f-2'), isNot(contains('النتيجة')));
    } finally {
      handle.dispose();
    }
  });

  testWidgets('at text x2 the header grows and the name keeps one line', (
    tester,
  ) async {
    await _pump(tester, textScale: 2);

    expect(tester.takeException(), isNull);
    expect(_headersHeight(tester), 116);
    expect(_name(tester).maxLines, 1);
  });
}
