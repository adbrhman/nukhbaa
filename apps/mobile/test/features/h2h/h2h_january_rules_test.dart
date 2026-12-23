/// NK452a: the rules a player reads from January 2027 say the absence rules
/// the server runs, not December's.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/h2h/h2h_screen.dart';
import 'package:mobile/features/h2h/h2h_texts.dart';
import 'package:mobile/l10n/app_localizations.dart';

Future<String> _readRules(WidgetTester tester, String monthStart) async {
  tester.view.physicalSize = const Size(1080, 12000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: H2hRulesList(monthStart: monthStart),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((Text text) => text.data ?? '')
      .join('\n');
}

void main() {
  for (final String month in <String>['2027-01-01', '2027-02-01']) {
    testWidgets('$month reads the January absence rules', (tester) async {
      final String all = await _readRules(tester, month);

      expect(all, contains('الغياب في المجموعات 1 إلى 16'));
      expect(all, contains('من لم يتوقّع في الجولة 1 يهبط'));
      expect(all, contains('غبت الجولة التالية مباشرة تهبط'));
      expect(all, contains('المجموعة 17 فما بعدها'));
      expect(all, contains('يُقدَّم الاحتياط'));
      expect(all, contains('تواجه نقاط لاعب حاضر'));
      expect(all, contains('إذا غاب خصمك وأنت توقّعت'));
      expect(all, contains('مقعدًا شاغرًا'));
      expect(all, isNot(contains('الغياب في كل المجموعات')));
      expect(all, isNot(contains('بعد جولتين متتاليتين')));
      expect(all, isNot(contains('مجموعة الغائبين')));
      expect(all, isNot(contains('تركه غائب')));
    });
  }

  testWidgets('December keeps its own absence rules', (tester) async {
    final String all = await _readRules(tester, '2026-12-01');

    expect(all, contains('الغياب في كل المجموعات'));
    expect(all, contains('مجموعة الغائبين'));
    expect(all, isNot(contains('تواجه نقاط لاعب حاضر')));
  });

  test('the admin absence tab words follow January', () {
    expect(
      h2hAbsenceActiveNote('2027-01-01'),
      'الهبوط بالغياب يعمل في المجموعات 1 إلى 16.',
    );
    final String rule = h2hAbsenceRuleNote('2027-01-01');
    expect(rule, contains('المجموعة 17 فما بعدها'));
    expect(rule, contains('الاحتياط'));
    expect(rule, isNot(contains('المجموعة التي تلي مجموعته')));
    expect(
      h2hAbsenceRuleNote('2026-12-01'),
      contains('المجموعة التي تلي مجموعته'),
    );
  });
}
