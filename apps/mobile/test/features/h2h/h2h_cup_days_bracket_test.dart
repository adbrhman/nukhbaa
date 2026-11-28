// NK362F_T1
/// «جدول الأيام» على كأس الشجرة الواحدة (سكربت 362f): أربعة أيام بدور في كل
/// يوم، عنوان كل دور «كأس النخبة · الدور»، ويفتح على دور الـ16 الجاري بثمانية
/// أزواج؛ والدور الذي لا أزواج له بعده يقول إن مواجهاته تتحدد بفائزي المرحلة
/// السابقة لا إنها تُسحب؛ ومسارات نوفمبر بنصها القديم؛ وعند 360px ونص x2 بلا
/// فيض. الودجة بـ AppTheme الحقيقي وعلى لوحة كأس حقيقية، ولا تقرأ الساعة.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/h2h/h2h_cup_texts.dart';
import 'package:mobile/features/h2h/widgets/h2h_cup_days.dart';
import 'package:mobile/l10n/app_localizations.dart';

H2hCupPlayerDto _p(int n, {bool long = false}) => H2hCupPlayerDto(
  userId: 'u$n',
  displayName: long ? 'عبدالرحمن بن محمد العتيبي $n' : 'لاعب $n',
  groupNumber: 1,
  isMe: n == 1,
);

H2hCupBoardPairDto _pair(int slot, int home, int away, {bool long = false}) =>
    H2hCupBoardPairDto(
      slot: slot,
      home: _p(home, long: long),
      away: _p(away, long: long),
      decided: false,
      fixtures: const <H2hCupBoardFixtureDto>[],
    );

H2hCupBoardStageDto _stage(
  String round,
  int cupDay,
  String phase,
  String day, [
  List<H2hCupBoardPairDto> pairs = const <H2hCupBoardPairDto>[],
]) => H2hCupBoardStageDto(
  round: round,
  cupDay: cupDay,
  phase: phase,
  attempt: 1,
  pairs: pairs,
  day: day,
);

/// كأس الشجرة: دور الـ16 جارٍ بثمانية أزواج، وما بعده لم يُحدَّد.
H2hCupBoardDto _bracket({bool long = false}) => H2hCupBoardDto(
  monthStart: '2026-12-01',
  paths: <H2hCupBoardPathDto>[
    H2hCupBoardPathDto(
      place: 1,
      stages: <H2hCupBoardStageDto>[
        _stage('round16', 1, 'live', '2026-12-21', <H2hCupBoardPairDto>[
          for (int i = 0; i < 8; i++)
            _pair(i + 1, 2 * i + 1, 2 * i + 2, long: long),
        ]),
        _stage('quarter', 2, 'waiting', '2026-12-22'),
        _stage('semi', 3, 'waiting', '2026-12-23'),
        _stage('final', 4, 'waiting', '2026-12-24'),
      ],
    ),
  ],
);

/// مسار من مسارات نوفمبر: نصف نهائي جارٍ بزوجين، ونهائي لم يُسحب.
H2hCupBoardDto _classic() => H2hCupBoardDto(
  monthStart: '2026-11-01',
  paths: <H2hCupBoardPathDto>[
    H2hCupBoardPathDto(
      place: 1,
      stages: <H2hCupBoardStageDto>[
        _stage('semi', 1, 'live', '2026-11-23', <H2hCupBoardPairDto>[
          _pair(1, 1, 2),
          _pair(2, 3, 4),
        ]),
        _stage('final', 2, 'waiting', '2026-11-24'),
      ],
    ),
  ],
);

Future<void> _mount(
  WidgetTester tester,
  H2hCupBoardDto board, {
  double width = 1080,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(child: H2hCupDaysView(board: board)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(Key(key));

/// نص القطعة ذات المفتاح، وهي Text واحدة.
String _text(WidgetTester tester, String key) {
  final Finder found = _key(key);
  expect(found, findsOneWidget, reason: key);
  return tester.widget<Text>(found).data ?? '';
}

void main() {
  test('only a round after the first of the bracket waits for winners', () {
    const String waitsWinners = 'تتحدد المواجهات بفائزي المرحلة السابقة';
    const String drawn = 'تُسحب المواجهات عند جدولة المرحلة';
    expect(
      h2hCupBoardStageEmpty('waiting', round: 'round16', bracket: true),
      drawn,
    );
    for (final String round in <String>['quarter', 'semi', 'final']) {
      expect(
        h2hCupBoardStageEmpty('waiting', round: round, bracket: true),
        waitsWinners,
        reason: round,
      );
    }
    expect(h2hCupBoardStageEmpty('waiting'), drawn);
    expect(h2hCupBoardStageEmpty('waiting', round: 'final'), drawn);
    expect(
      h2hCupBoardStageEmpty('skipped', round: 'quarter', bracket: true),
      'لا تُلعب هذه المرحلة في هذا المسار',
    );
  });

  testWidgets('four days, a round a day, opening on the live round of 16', (
    tester,
  ) async {
    await _mount(tester, _bracket());

    expect(_text(tester, 'h2h.cupDays.heading'), 'جدول الأيام');
    for (final int day in <int>[1, 2, 3, 4]) {
      expect(_text(tester, 'h2h.cupDays.tab.$day.number'), '$day');
    }
    expect(_text(tester, 'h2h.cupDays.tab.1.date'), '21 ديسمبر');
    expect(_text(tester, 'h2h.cupDays.tab.4.date'), '24 ديسمبر');
    expect(_text(tester, 'h2h.cupDays.day'), 'اليوم الأول');
    expect(_text(tester, 'h2h.cupDays.slot.1.1'), 'كأس النخبة · دور الـ16');
    for (int slot = 1; slot <= 8; slot++) {
      expect(
        _key('h2h.cupDays.pair.1.round16.$slot'),
        findsOneWidget,
        reason: 'pair $slot',
      );
    }
    expect(_key('h2h.cupDays.slot.2.1'), findsNothing);
  });

  testWidgets('a later round says its winners decide it, never a draw', (
    tester,
  ) async {
    await _mount(tester, _bracket());

    const Map<int, String> rounds = <int, String>{
      2: 'ربع النهائي',
      3: 'نصف النهائي',
      4: 'النهائي',
    };
    for (final MapEntry<int, String> r in rounds.entries) {
      await _tap(tester, 'h2h.cupDays.tab.${r.key}');
      expect(
        _text(tester, 'h2h.cupDays.slot.${r.key}.1'),
        'كأس النخبة · ${r.value}',
      );
      expect(_key('h2h.cupDays.empty.${r.key}.1'), findsOneWidget);
      expect(
        _text(tester, 'h2h.cupDays.empty.${r.key}.1.text'),
        'تتحدد المواجهات بفائزي المرحلة السابقة',
      );
    }
  });

  testWidgets('the three-path months keep their own words', (tester) async {
    await _mount(tester, _classic());

    await _tap(tester, 'h2h.cupDays.tab.2');
    expect(_text(tester, 'h2h.cupDays.slot.2.1'), 'أوائل المجموعات · النهائي');
    expect(
      _text(tester, 'h2h.cupDays.empty.2.1.text'),
      'تُسحب المواجهات عند جدولة المرحلة',
    );
  });

  testWidgets('it holds at 360px and text x2 with long names, no overflow', (
    tester,
  ) async {
    await _mount(tester, _bracket(long: true), width: 360, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(_key('h2h.cupDays.pair.1.round16.8'), findsOneWidget);

    await _tap(tester, 'h2h.cupDays.tab.3');
    expect(tester.takeException(), isNull);
    expect(_key('h2h.cupDays.empty.3.1'), findsOneWidget);
  });
}
