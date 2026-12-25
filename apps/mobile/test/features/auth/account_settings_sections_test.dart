/// The settings page sections (NKscr12) through the real [AccountSettingsScreen]
/// and the real theme: privacy rows have their own card, friend groups carry
/// one name, and the page holds at 360px with text x2.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/auth/account_settings_screen.dart';
import 'package:mobile/features/auth/widgets/account_menu.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

Future<void> _pump(WidgetTester tester, Size size) async {
  final AuthHarness harness = buildAuthHarness(
    (request) async => http.Response('not found', 404),
    seedToken: 'jwt',
  );
  addTearDown(harness.dispose);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AccountSettingsScreen(checkPrivacyOptions: () async => true),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the privacy rows share one card, away from the rules', (
    tester,
  ) async {
    await _pump(tester, const Size(1080, 2400));

    final Finder privacy = find.byKey(const Key('accountSettings.privacy'));
    for (final String row in <String>[
      'account.blocked',
      'account.privacy',
      'account.privacyOptions',
    ]) {
      expect(
        find.descendant(of: privacy, matching: find.byKey(Key(row))),
        findsOneWidget,
      );
    }

    final Finder rulesCard = find.ancestor(
      of: find.byKey(const Key('account.rules')),
      matching: find.byType(AccountMenuCard),
    );
    expect(
      find.descendant(of: rulesCard, matching: find.byType(AccountMenuRow)),
      findsOneWidget,
    );
  });

  testWidgets('friend groups carry one name', (tester) async {
    await _pump(tester, const Size(1080, 2400));

    expect(find.text('الشلة'), findsOneWidget);
    expect(find.text('شلاتي'), findsOneWidget);
    expect(find.text('مجموعاتي'), findsNothing);
  });

  testWidgets('no overflow at 360px with text x2', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pump(tester, const Size(360, 3200));

    await tester.ensureVisible(
      find.byKey(const Key('account.deleteAccount'), skipOffstage: false),
    );
    expect(tester.takeException(), isNull);
  });
}
