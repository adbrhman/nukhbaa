/// The sole-exact-score rule reads plainly: no start date that has passed and
/// no word that read as another (NKtop01e).
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/auth/rules_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

void main() {
  for (final (String code, String sentence) in <(String, String)>[
    (
      'ar',
      'إن كنت الوحيد بين كل المتوقعين الذي أصاب النتيجة الدقيقة لمباراة، تحصل على 6 نقاط، و9 نقاط إن كانت دبلك',
    ),
    (
      'en',
      "The only player of all to call a match's exact score gets 6 points, or 9 on his double",
    ),
  ]) {
    testWidgets('the sole exact score rule, $code', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(code),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const RulesScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // The whole sentence, from its first word: nothing precedes it.
      expect(
        find.descendant(
          of: find.byKey(const Key('rules.soloExact')),
          matching: find.text(sentence),
        ),
        findsOneWidget,
      );
    });
  }
}
