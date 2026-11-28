/// The Hall of Fame on the Elite Cup of a bracket month (script 362g): from
/// December 2026 the cup has one title, path 1, so the hall shows one card per
/// month under the singular heading and none for the second and third paths,
/// and the screen still fits a 360-wide phone at double text size.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/champions_providers.dart';
import 'package:mobile/features/leaderboards/cup_champions_providers.dart';
import 'package:mobile/features/leaderboards/hall_of_fame_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

CupChampionDto _title(
  String month,
  int place,
  String name, {
  String how = 'final',
  String? decidedAt,
}) => CupChampionDto(
  monthStart: month,
  place: place,
  how: how,
  userId: 'u-$month-$place',
  displayName: name,
  decidedAt: decidedAt,
);

/// The hall with no crowned month and [champions] in the cup. The view is
/// tall enough that the whole list is built (a `ListView` builds only what is
/// on screen), so every absence checked below is a real one.
Future<void> _pump(
  WidgetTester tester,
  List<CupChampionDto> champions, {
  required DateTime now,
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(360, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        monthChampionsProvider.overrideWith(
          (ref) async => const MonthChampionsDto(champions: []),
        ),
        cupChampionsProvider.overrideWith(
          (ref) async => CupChampionsDto(champions: champions),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: HallOfFameScreen(now: now),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // The last widget of the list is built: nothing below is left unbuilt.
  expect(find.byKey(const Key('hall.legends.empty')), findsOneWidget);
}

void main() {
  final DateTime now = DateTime.utc(2026, 12, 20, 12);

  testWidgets('a December title shows alone under the singular heading', (
    tester,
  ) async {
    await _pump(tester, <CupChampionDto>[
      _title(
        '2026-12-01',
        1,
        'bracket-one',
        decidedAt: '2026-12-04T12:00:00.000Z',
      ),
    ], now: now);
    expect(find.byKey(const Key('hall.section.cup')), findsOneWidget);
    expect(find.text('بطل كأس النخبة'), findsOneWidget);
    expect(find.text('أبطال كأس النخبة'), findsNothing);
    expect(find.text('ديسمبر 2026'), findsOneWidget);
    expect(
      find.byKey(const Key('hall.cup.champion.2026-12-01.1')),
      findsOneWidget,
    );
    expect(find.text('bracket-one'), findsOneWidget);
    expect(find.text('كأس النخبة · فاز في النهائي'), findsOneWidget);
    expect(
      find.byKey(const Key('hall.cup.champion.2026-12-01.2')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('hall.cup.champion.2026-12-01.3')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a champion crowned without a final says so', (tester) async {
    await _pump(tester, <CupChampionDto>[
      _title('2026-12-01', 1, 'bracket-one', how: 'walkover'),
    ], now: now);
    expect(find.text('كأس النخبة · تُوِّج بلا خصم في النهائي'), findsOneWidget);
    expect(find.text('كأس النخبة · فاز في النهائي'), findsNothing);
  });

  testWidgets('two bracket months keep one card each, newest first', (
    tester,
  ) async {
    await _pump(tester, <CupChampionDto>[
      _title('2027-01-01', 1, 'jan-one'),
      _title('2026-12-01', 1, 'dec-one'),
    ], now: DateTime.utc(2027, 1, 20));
    expect(find.text('بطل كأس النخبة'), findsOneWidget);
    expect(find.text('يناير 2027'), findsOneWidget);
    expect(find.text('ديسمبر 2026'), findsOneWidget);
    final Finder jan = find.byKey(const Key('hall.cup.champion.2027-01-01.1'));
    final Finder dec = find.byKey(const Key('hall.cup.champion.2026-12-01.1'));
    expect(jan, findsOneWidget);
    expect(dec, findsOneWidget);
    expect(tester.getTopLeft(jan).dy, lessThan(tester.getTopLeft(dec).dy));
  });

  testWidgets('a November runner-up past its 48 hours stays out', (
    tester,
  ) async {
    const String decided = '2026-11-07T12:00:00.000Z';
    await _pump(tester, <CupChampionDto>[
      _title('2026-12-01', 1, 'dec-one'),
      _title('2026-11-01', 1, 'nov-one', decidedAt: decided),
      _title('2026-11-01', 2, 'nov-two', decidedAt: decided),
      _title('2026-11-01', 3, 'nov-three', decidedAt: decided),
    ], now: now);
    expect(
      find.byKey(const Key('hall.cup.champion.2026-12-01.1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('hall.cup.champion.2026-11-01.1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('hall.cup.champion.2026-11-01.2')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('hall.cup.champion.2026-11-01.3')),
      findsNothing,
    );
    expect(find.text('بطل كأس النخبة'), findsOneWidget);
  });

  testWidgets('a long name fits 360 wide at double text size', (tester) async {
    await _pump(
      tester,
      <CupChampionDto>[
        _title(
          '2026-12-01',
          1,
          'محمد عبدالرحمن بن عبدالعزيز الشمري الدوسري القحطاني',
          how: 'walkover',
        ),
      ],
      now: now,
      textScale: 2,
    );
    expect(
      find.byKey(const Key('hall.cup.champion.2026-12-01.1')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
