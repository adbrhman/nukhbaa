/// The match details page (script 118) on Paris FC 4-3 Rennes FC as
/// Highlightly told it on 2026-10-19: the real page over the real
/// `api_client`, with only the HTTP answer faked ([buildAdminHarness]).
library;

import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/competition/team_identity.dart';
import 'package:mobile/features/fixture_prediction/widgets/fixture_predictions_board_page.dart';
import 'package:mobile/features/fixture_prediction/widgets/match_details_page.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/current_month_fixtures_harness.dart' as cm;

MatchEventDto _e(
  String minute,
  String kind,
  bool home,
  String player, {
  String? assist,
}) => MatchEventDto(
  minute: minute,
  kind: kind,
  home: home,
  player: player,
  assist: assist,
);

final MatchDetailsDto _story = MatchDetailsDto(
  fixtureId: 'f-paris',
  available: true,
  halfTimeHome: 2,
  halfTimeAway: 1,
  venue: 'Stade Jean Bouin',
  referee: 'Willy Delajod',
  round: 'Regular Season - 8',
  events: <MatchEventDto>[
    _e('14', 'goal', true, 'Maxime López', assist: 'Lassine Sinayoko'),
    _e('23', 'yellow_card', false, 'Przemysław Frankowski'),
    _e('29', 'penalty_goal', false, 'Esteban Lepaul'),
    _e('32', 'yellow_card', false, 'Djaoui Cissé'),
    _e('36', 'yellow_card', false, 'Adrien Thomasson'),
    _e('36', 'yellow_card', false, 'Anthony Rouault'),
    _e('42', 'yellow_card', true, 'Samir Chergui'),
    _e('45+4', 'goal', true, 'Maxime López', assist: 'Lassine Sinayoko'),
    _e('45', 'substitution', false, 'Adrien Thomasson'),
    _e('45', 'substitution', false, 'Ludovic Blas'),
    _e('45', 'substitution', false, 'Przemysław Frankowski'),
    _e('51', 'var_goal_cancelled', false, 'Sebastian Szymański'),
    _e('62', 'substitution', false, 'Djaoui Cissé'),
    _e('67', 'yellow_card', true, 'Ilan Kebbal'),
    _e('70', 'substitution', true, 'Pablo Pagis'),
    _e('74', 'penalty_goal', false, 'Esteban Lepaul'),
    _e('76', 'goal', true, 'Lassine Sinayoko'),
    _e('79', 'substitution', true, 'Hamari Traore'),
    _e('79', 'substitution', false, 'Issa Soumaré'),
    _e('79', 'substitution', true, 'Ilan Kebbal'),
    _e('86', 'substitution', true, 'Luca Koleosho'),
    _e('86', 'substitution', true, 'Samir Chergui'),
    _e('88', 'penalty_goal', false, 'Esteban Lepaul'),
    _e('90+3', 'other', true, 'Lassine Sinayoko'),
    _e('90+5', 'yellow_card', true, 'Hamari Traore'),
    _e('90+7', 'penalty_goal', true, 'Lassine Sinayoko'),
  ],
);

const CurrentMonthFixtureItemDto _item = CurrentMonthFixtureItemDto(
  competitionId: 'c-1',
  competitionName: 'شهر 10',
  seasonLabel: '10/2026',
  fixture: SeasonFixtureCardDto(
    seasonId: 's-10',
    fixtureId: 'f-paris',
    homeTeam: 'باريس إف سي',
    awayTeam: 'رين',
    kickoffAt: '2026-10-18T15:15:00.000Z',
    leagueName: 'الدوري الفرنسي',
  ),
  resultHomeGoals: 4,
  resultAwayGoals: 3,
);

Future<AdminHarness> _pump(
  WidgetTester tester,
  http.Response answer, {
  Size size = const Size(900, 3000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final AdminHarness harness = buildAdminHarness((request) async {
    if (request.url.path == '/fixtures/f-paris/details') return answer;
    return errorEnvelope(404, 'test.unrouted', request.url.path);
  });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const MatchDetailsPage(
          item: _item,
          home: ResolvedTeamIdentity(displayName: 'باريس إف سي'),
          away: ResolvedTeamIdentity(displayName: 'رين'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

/// Where [digit] is drawn, from the left, in the text keyed [key].
double _leftOf(WidgetTester tester, String key, String digit) {
  final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
    find.byKey(Key(key)),
  );
  final int at = paragraph.text.toPlainText().indexOf(digit);
  expect(at, isNonNegative);
  return paragraph
      .getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 1))
      .single
      .left;
}

const FixturePredictionDto _myCall = FixturePredictionDto(
  id: 'p-1',
  participantId: 'part-1',
  fixtureId: 'f-paris',
  submittedAt: '2026-10-18T10:00:00.000Z',
  homeGoals: 4,
  awayGoals: 3,
  isDouble: false,
);

const MyFixtureScoreDto _exact = MyFixtureScoreDto(
  participantId: 'part-1',
  fixtureId: 'f-paris',
  grade: 'exact_scoreline',
  points: 3,
  resultHomeGoals: 4,
  resultAwayGoals: 3,
);

const Key _verdict = Key('currentMonthFixtures.verdict.f-paris');
const Key _points = Key('currentMonthFixtures.points.f-paris');
const Key _reveal = Key('currentMonthFixtures.reveal.f-paris');

/// The page with the viewer's own reads: [calls] as their predictions (null:
/// the read fails) and [score] as the grade of this match.
Future<void> _pumpMine(
  WidgetTester tester, {
  required List<FixturePredictionDto>? calls,
  MyFixtureScoreDto? score,
  Size size = const Size(900, 3000),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final cm.CurrentMonthFixturesHarness harness = cm
      .buildCurrentMonthFixturesHarness((request) async {
        final String path = request.url.path;
        if (path == '/fixtures/f-paris/details') return _json(_story.toJson());
        if (path == '/feed/current-month-fixtures') {
          return _json(<Object>[_item.toJson()]);
        }
        if (path == '/me/fixture-predictions' && calls != null) {
          return _json(<Object>[
            for (final FixturePredictionDto call in calls) call.toJson(),
          ]);
        }
        if (path == '/me/fixture-scores') {
          return _json(<Object>[if (score != null) score.toJson()]);
        }
        return errorEnvelope(404, 'test.unrouted', path);
      });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const MatchDetailsPage(
          item: _item,
          home: ResolvedTeamIdentity(displayName: 'باريس إف سي'),
          away: ResolvedTeamIdentity(displayName: 'رين'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the viewer call and its points show under the card', (
    tester,
  ) async {
    await _pumpMine(
      tester,
      calls: const <FixturePredictionDto>[_myCall],
      score: _exact,
    );
    final AppLocalizations l10n = AppLocalizations.of(
      tester.element(find.byType(MatchDetailsPage)),
    );

    expect(
      tester.widget<Text>(find.byKey(_points)).data,
      l10n.pointsAbbreviated(3),
    );
    expect(
      find.descendant(of: find.byKey(_verdict), matching: find.text('3 - 4')),
      findsOneWidget,
    );
    expect(find.text(l10n.historyGradeExact), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(_verdict)).dy,
      greaterThan(
        tester.getBottomLeft(find.byKey(const Key('matchDetails.header'))).dy,
      ),
    );
  });

  testWidgets('a match the viewer did not predict says so', (tester) async {
    await _pumpMine(tester, calls: const <FixturePredictionDto>[]);

    expect(find.text('لم تتوقّع'), findsOneWidget);
    expect(find.byKey(_points), findsNothing);
    expect(find.byKey(_reveal), findsOneWidget);
  });

  testWidgets('a failed read of the calls claims nothing', (tester) async {
    await _pumpMine(tester, calls: null);

    expect(find.text('لم تتوقّع'), findsNothing);
    expect(find.byKey(_points), findsNothing);
    expect(find.byKey(_reveal), findsOneWidget);
  });

  testWidgets('the button opens everyone predictions', (tester) async {
    await _pumpMine(tester, calls: const <FixturePredictionDto>[_myCall]);

    await tester.tap(find.byKey(_reveal));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(find.byType(FixturePredictionsBoardPage), findsOneWidget);
  });

  testWidgets('the points fit a 360px phone at text x2', (tester) async {
    await _pumpMine(
      tester,
      calls: const <FixturePredictionDto>[_myCall],
      score: _exact,
      size: const Size(360, 6000),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(_points), findsOneWidget);
  });

  testWidgets('the goals and cards show with their minutes, the ruled-out '
      'goal struck through, substitutions left out', (tester) async {
    await _pump(tester, _json(_story.toJson()));

    // The score sits home side first in the reader's direction.
    expect(find.text('3 - 4'), findsOneWidget);
    expect(find.text('الشوط الأول:'), findsOneWidget);
    // Each score is drawn under its own crest: the home side's (4, and 2
    // at half time) on the right in Arabic, the away side's on the left.
    expect(
      _leftOf(tester, 'matchDetails.score', '4'),
      greaterThan(_leftOf(tester, 'matchDetails.score', '3')),
    );
    expect(
      _leftOf(tester, 'matchDetails.halfTimeScore', '2'),
      greaterThan(_leftOf(tester, 'matchDetails.halfTimeScore', '1')),
    );
    expect(find.text('الدوري الفرنسي'), findsOneWidget);
    expect(find.text('الجولة 8'), findsOneWidget);
    expect(find.text('Stade Jean Bouin'), findsOneWidget);

    // 7 goals, 7 yellow cards and the VAR's cancelled goal: 15 lines in
    // match time, one a row (script 120), the 45+4 goal before the break
    // and the 51st minute after it, the home side's on the right in Arabic.
    expect(find.byKey(const Key('matchDetails.event.14')), findsOneWidget);
    expect(find.byKey(const Key('matchDetails.event.15')), findsNothing);
    expect(find.byKey(const Key('matchDetails.timeline')), findsOneWidget);
    Finder line(int i) => find.byKey(Key('matchDetails.event.$i'));
    for (int i = 1; i < 15; i++) {
      expect(
        tester.getTopLeft(line(i)).dy,
        greaterThan(tester.getTopLeft(line(i - 1)).dy),
        reason: 'event $i is under event ${i - 1}',
      );
    }
    expect(find.text("45+4'"), findsOneWidget);
    final double breakY = tester
        .getCenter(find.byKey(const Key('matchDetails.halfTimeBreak')))
        .dy;
    expect(breakY, greaterThan(tester.getBottomLeft(line(7)).dy));
    expect(breakY, lessThan(tester.getTopLeft(line(8)).dy));
    expect(
      find.descendant(
        of: find.byKey(const Key('matchDetails.halfTimeBreak')),
        matching: find.text('1 - 2'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getCenter(line(0)).dx,
      greaterThan(tester.getCenter(line(1)).dx),
    );
    // The goal's maker under its scorer; the referee under the ground.
    expect(find.text('صناعة: Lassine Sinayoko'), findsNWidgets(2));
    expect(find.text('الحكم: Willy Delajod'), findsOneWidget);

    // As on Sports Mole, each line's mark is towards the middle: left of the
    // name on the home side, right of it on the away side.
    final Finder firstHome = find.byKey(const Key('matchDetails.event.0'));
    expect(
      tester
          .getCenter(
            find.descendant(
              of: firstHome,
              matching: find.byIcon(Icons.sports_soccer_rounded),
            ),
          )
          .dx,
      lessThan(tester.getCenter(find.text('Maxime López').first).dx),
    );
    final Finder firstAwayGoal = find.byKey(const Key('matchDetails.event.2'));
    expect(
      tester
          .getCenter(
            find.descendant(
              of: firstAwayGoal,
              matching: find.byIcon(Icons.sports_soccer_rounded),
            ),
          )
          .dx,
      greaterThan(tester.getCenter(find.text('Esteban Lepaul (ج)').first).dx),
    );

    expect(find.text("90+7'"), findsOneWidget);
    expect(find.text("45+4'"), findsOneWidget);
    expect(find.text('Pablo Pagis'), findsNothing);
    expect(find.text('Maxime López'), findsNWidgets(2));
    expect(find.text('Esteban Lepaul (ج)'), findsNWidgets(3));
    expect(find.text('Lassine Sinayoko (ج)'), findsOneWidget);
    final Text cancelled = tester.widget<Text>(
      find.text('Sebastian Szymański (ألغاه الفيديو)'),
    );
    final TextSpan player =
        (cancelled.textSpan! as TextSpan).children!.first as TextSpan;
    expect(player.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('a story not read yet says so', (tester) async {
    await _pump(
      tester,
      _json(
        const MatchDetailsDto(fixtureId: 'f-paris', available: false).toJson(),
      ),
    );

    expect(find.byKey(const Key('matchDetails.notYet')), findsOneWidget);
    expect(find.text('3 - 4'), findsOneWidget);
  });

  testWidgets('a match whose story will not come says so, not later', (
    tester,
  ) async {
    await _pump(
      tester,
      _json(
        const MatchDetailsDto(
          fixtureId: 'f-paris',
          available: false,
          closed: true,
        ).toJson(),
      ),
    );

    expect(find.byKey(const Key('matchDetails.none')), findsOneWidget);
    expect(find.byKey(const Key('matchDetails.notYet')), findsNothing);
    expect(find.text('3 - 4'), findsOneWidget);
  });

  testWidgets('a failure says so with a retry', (tester) async {
    await _pump(tester, errorEnvelope(503, 'db.query_timeout', 'timed out'));

    expect(find.byKey(const Key('matchDetails.error')), findsOneWidget);
    expect(find.byKey(const Key('matchDetails.retry')), findsOneWidget);
  });

  testWidgets('a name on two lines keeps its minute next to it', (
    tester,
  ) async {
    await _pump(tester, _json(_story.toJson()), size: const Size(360, 3000));

    final RenderParagraph name = tester.renderObject<RenderParagraph>(
      find.text('Przemys\u0142aw Frankowski'),
    );
    final String text = name.text.toPlainText();
    double left = double.infinity;
    double right = double.negativeInfinity;
    // Each glyph but the spaces: a space where a line breaks sits at the
    // paragraph's far end in Arabic, outside the drawn name.
    for (var i = 0; i < text.length; i++) {
      if (text[i] == ' ') {
        continue;
      }
      for (final box in name.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      )) {
        if (box.left < left) {
          left = box.left;
        }
        if (box.right > right) {
          right = box.right;
        }
      }
    }
    final first = name
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        )
        .single;
    // It wraps, and its box is no wider than the name drawn in it, so the
    // minute beside the box sits beside the name.
    expect(name.size.height, greaterThan(first.bottom - first.top + 1));
    expect(name.size.width, closeTo(right - left, 0.5));
  });

  testWidgets('it fits a 360px phone at text x2', (tester) async {
    await _pump(
      tester,
      _json(_story.toJson()),
      size: const Size(360, 3000),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('matchDetails.event.0')), findsOneWidget);
    expect(find.byKey(const Key('matchDetails.eventsStacked')), findsOneWidget);
  });
}
