// NK370_04
/// ورقة تفاصيل المواجهة من جدول الأيام: الضغط على زوج في دور الـ16 يفتح
/// ورقة بالدور واليوم، واللاعبين ونقاطهما من الخادم، ومباريات المواجهة
/// بتوقع الخصم محجوباً قبل الانطلاق؛ وزوج بلا مباريات يقول ذلك، وزوج بلا
/// نقاط يكتب «ضد» ولا يخترع رقماً.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
// NK444_09
import 'package:mobile/features/h2h/h2h_cup_texts.dart';
import 'package:mobile/features/h2h/widgets/h2h_cup_days.dart';
import 'package:mobile/features/h2h/widgets/h2h_cup_tree.dart';
import 'package:mobile/l10n/app_localizations.dart';

H2hCupPlayerDto _p(String id, String name, {bool me = false}) =>
    H2hCupPlayerDto(userId: id, displayName: name, groupNumber: 1, isMe: me);

H2hCupBoardFixtureDto _fixture(String id) => H2hCupBoardFixtureDto(
  fixtureId: id,
  homeTeam: 'الهلال',
  awayTeam: 'النصر',
  state: 'not_started',
  kickoffAt: '2026-12-20T17:00:00Z',
  homeSide: const H2hCupBoardSideDto(
    revealed: true,
    pick: H2hPickDto(homeGoals: 2, awayGoals: 1, isDouble: false),
  ),
  awaySide: const H2hCupBoardSideDto.hidden(),
);

H2hCupBoardPairDto _pair(
  int slot,
  String home,
  String away, {
  List<H2hCupBoardFixtureDto> fixtures = const <H2hCupBoardFixtureDto>[],
  int? homePoints,
  int? awayPoints,
}) => H2hCupBoardPairDto(
  slot: slot,
  home: _p('h$slot', home, me: slot == 1),
  away: _p('a$slot', away),
  decided: false,
  homePoints: homePoints,
  awayPoints: awayPoints,
  fixtures: fixtures,
);

H2hCupBoardDto _board() => H2hCupBoardDto(
  monthStart: '2026-12-01',
  paths: <H2hCupBoardPathDto>[
    H2hCupBoardPathDto(
      place: 1,
      stages: <H2hCupBoardStageDto>[
        H2hCupBoardStageDto(
          round: 'round16',
          cupDay: 1,
          phase: 'scheduled',
          attempt: 1,
          day: '2026-12-20',
          pairs: <H2hCupBoardPairDto>[
            _pair(
              1,
              'سامي',
              'نورة',
              fixtures: <H2hCupBoardFixtureDto>[_fixture('f1')],
              homePoints: 3,
              awayPoints: 5,
            ),
            _pair(2, 'عمر', 'هدى'),
          ],
        ),
      ],
    ),
  ],
);

// NK444_10
H2hCupPlayerDto _who(String id, String name, int group) => H2hCupPlayerDto(
  userId: id,
  displayName: name,
  groupNumber: group,
  isMe: false,
);

/// A pair level on the day, with the league months of the quarter-final the
/// owner checked on 2026-12-21.
H2hCupBoardPairDto _decidedPair({
  required String? outcome,
  String? winner = 'h',
  int homePoints = 9,
  int awayPoints = 9,
}) => H2hCupBoardPairDto(
  slot: 1,
  home: _who('h', 'اسامه خالد', 1),
  away: _who('a', 'Mohanned Arref', 3),
  decided: true,
  winnerUserId: winner,
  homePoints: homePoints,
  awayPoints: awayPoints,
  outcome: outcome,
  homeExact: 1,
  awayExact: 1,
  homeMonth: const H2hCupMonthDto(points: 102, exact: 33, leaguePoints: 36),
  awayMonth: const H2hCupMonthDto(points: 102, exact: 32, leaguePoints: 41),
  fixtures: const <H2hCupBoardFixtureDto>[],
);

H2hCupBoardDto _decidedBoard(H2hCupBoardPairDto pair) => H2hCupBoardDto(
  monthStart: '2026-12-01',
  paths: <H2hCupBoardPathDto>[
    H2hCupBoardPathDto(
      place: 1,
      stages: <H2hCupBoardStageDto>[
        H2hCupBoardStageDto(
          round: 'round16',
          cupDay: 1,
          phase: 'decided',
          attempt: 1,
          day: '2026-12-20',
          pairs: <H2hCupBoardPairDto>[pair],
        ),
      ],
    ),
  ],
);

Future<void> _mount(
  WidgetTester tester, {
  H2hCupBoardDto? board,
  double width = 1080,
  double textScale = 1,
  bool tree = false,
}) async {
  final H2hCupBoardDto shown = board ?? _board();
  tester.view.physicalSize = Size(width, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      // NK444_11
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          child: tree
              ? H2hCupTreeView(board: shown)
              : H2hCupDaysView(board: shown),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(Key(key));

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(_key(key)).data;

void main() {
  testWidgets('a pair of the round of 16 opens its details sheet', (
    WidgetTester tester,
  ) async {
    await _mount(tester);
    expect(_key('h2h.cupDays.hint'), findsOneWidget);
    expect(_key('h2h.cupPairSheet'), findsNothing);

    await tester.tap(_key('h2h.cupDays.pair.1.round16.1'));
    await tester.pumpAndSettle();

    expect(_key('h2h.cupPairSheet'), findsOneWidget);
    expect(_text(tester, 'h2h.cupPairSheet.title'), 'دور الـ16 · 20 ديسمبر');
    expect(_text(tester, 'h2h.cupPairSheet.home'), 'سامي');
    expect(_text(tester, 'h2h.cupPairSheet.away'), 'نورة');
    expect(_text(tester, 'h2h.cupPairSheet.homePoints'), '3');
    expect(_text(tester, 'h2h.cupPairSheet.awayPoints'), '5');
    expect(_text(tester, 'h2h.cupPairSheet.status'), 'مجدولة');
    expect(_key('h2h.cupPairSheet.fixtures'), findsOneWidget);
    expect(_key('h2h.cupPairSheet.fixtures.row.f1'), findsOneWidget);
    expect(
      _text(tester, 'h2h.cupPairSheet.fixtures.row.f1.away.hidden'),
      'تظهر بعد انطلاق المباراة',
    );
  });

  testWidgets('a pair with no fixture or points says so, no number made up', (
    WidgetTester tester,
  ) async {
    await _mount(tester);
    await tester.tap(_key('h2h.cupDays.pair.1.round16.2'));
    await tester.pumpAndSettle();

    expect(_key('h2h.cupPairSheet.noFixtures'), findsOneWidget);
    expect(_key('h2h.cupPairSheet.fixtures'), findsNothing);
    expect(_text(tester, 'h2h.cupPairSheet.versus'), 'ضد');
    expect(_key('h2h.cupPairSheet.homePoints'), findsNothing);
  });

  // NK444_06
  group('by what he won', () {
    const String why = 'h2h.cupPairSheet.why';

    Future<void> open(
      WidgetTester tester,
      H2hCupBoardPairDto pair, {
      double width = 1080,
      double textScale = 1,
    }) async {
      await _mount(
        tester,
        board: _decidedBoard(pair),
        width: width,
        textScale: textScale,
      );
      await tester.tap(_key('h2h.cupDays.pair.1.round16.1'));
      await tester.pumpAndSettle();
    }

    Finder inStep(String step, String key) =>
        find.descendant(of: _key('$why.step.$step'), matching: _key(key));

    testWidgets('level on the day: every step, and the league criterion that '
        'decided', (WidgetTester tester) async {
      await open(tester, _decidedPair(outcome: 'league'));

      expect(_text(tester, '$why.heading'), 'بماذا فاز');
      for (final H2hCupWhyStep step in H2hCupWhyStep.values) {
        expect(_key('$why.step.${step.name}'), findsOneWidget);
      }
      expect(_text(tester, '$why.step.points.note'), 'متساويان');
      expect(_text(tester, '$why.step.direction.note'), 'متساويان');
      expect(inStep('league', '$why.won'), findsOneWidget);
      expect(_text(tester, '$why.won'), 'هنا فاز اسامه خالد');
      expect(_text(tester, '$why.league.points.home'), '102');
      expect(_text(tester, '$why.league.points.away'), '102');
      expect(_text(tester, '$why.league.exact.home'), '33');
      expect(_text(tester, '$why.league.exact.away'), '32');
      expect(_text(tester, '$why.league.leaguePoints.home'), '36');
      expect(_text(tester, '$why.league.leaguePoints.away'), '41');
      expect(_key('$why.league.group'), findsNothing);
      expect(_text(tester, '$why.league.note'), h2hCupWhyLeagueNote);
    });

    testWidgets('decided by points: the later steps say nothing', (
      WidgetTester tester,
    ) async {
      await open(
        tester,
        _decidedPair(outcome: 'points', homePoints: 9, awayPoints: 7),
      );

      expect(inStep('points', '$why.won'), findsOneWidget);
      expect(_text(tester, '$why.step.points.home'), '9');
      expect(_text(tester, '$why.step.points.away'), '7');
      expect(_key('$why.step.exact.note'), findsNothing);
      expect(_key('$why.step.direction.note'), findsNothing);
      expect(_key('$why.league.points'), findsNothing);
    });

    testWidgets('decided by direction: named, with no made-up count', (
      WidgetTester tester,
    ) async {
      await open(tester, _decidedPair(outcome: 'direction'));

      expect(inStep('direction', '$why.won'), findsOneWidget);
      expect(_text(tester, '$why.step.direction.note'), 'أكثر عند اسامه خالد');
      expect(_key('$why.step.direction.home'), findsNothing);
    });

    testWidgets('a walkover names who did not predict', (
      WidgetTester tester,
    ) async {
      await open(tester, _decidedPair(outcome: 'walkover'));

      expect(inStep('predicted', '$why.won'), findsOneWidget);
      expect(
        _text(tester, '$why.step.predicted.note'),
        'لم يتوقع Mohanned Arref',
      );
    });

    testWidgets('neither predicted: both went out, no winner named', (
      WidgetTester tester,
    ) async {
      await open(tester, _decidedPair(outcome: 'both_absent', winner: null));

      expect(_text(tester, '$why.heading'), 'لماذا خرج الطرفان');
      expect(_text(tester, '$why.won'), 'هنا خرج الطرفان');
    });

    testWidgets('an undecided pair and a server with no reason show no card', (
      WidgetTester tester,
    ) async {
      await open(tester, _decidedPair(outcome: null));

      expect(_key('h2h.cupPairSheet'), findsOneWidget);
      expect(_key(why), findsNothing);
    });

    testWidgets('a 360px phone at text x2 shows the whole card without '
        'overflow', (WidgetTester tester) async {
      await open(
        tester,
        _decidedPair(outcome: 'league'),
        width: 360,
        textScale: 2,
      );

      expect(_key('$why.league.note'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the tree explains a decided pair too', (
      WidgetTester tester,
    ) async {
      await _mount(
        tester,
        board: _decidedBoard(_decidedPair(outcome: 'league')),
        tree: true,
      );
      expect(_key('h2h.cupTree.why'), findsNothing);

      await tester.tap(_key('h2h.cupTree.box.0.1'));
      await tester.pumpAndSettle();

      expect(_key('h2h.cupTree.why'), findsOneWidget);
      expect(_text(tester, 'h2h.cupTree.why.won'), 'هنا فاز اسامه خالد');
    });
  });
}
