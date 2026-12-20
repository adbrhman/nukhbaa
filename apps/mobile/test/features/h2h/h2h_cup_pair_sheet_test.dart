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
import 'package:mobile/features/h2h/widgets/h2h_cup_days.dart';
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

Future<void> _mount(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(child: H2hCupDaysView(board: _board())),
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
}
