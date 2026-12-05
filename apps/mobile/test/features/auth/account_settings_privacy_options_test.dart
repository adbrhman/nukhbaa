/// The privacy options row on the settings page (script 07b): it shows only
/// where the SDK asks for it, opens the form on a tap, and a failing check
/// leaves the page as it was. The SDK answers are replaced through the page's
/// own parameters; the socket is the faked one of [buildAuthHarness].
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/auth/account_settings_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

const Key _row = Key('account.privacyOptions');

Future<void> _pump(
  WidgetTester tester,
  AuthHarness harness,
  Widget home,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

AuthHarness _harness() => buildAuthHarness(
  (request) async => http.Response('not found', 404),
  seedToken: 'jwt',
);

void main() {
  testWidgets('no row where the SDK does not ask for it', (tester) async {
    final AuthHarness harness = _harness();
    addTearDown(harness.dispose);

    await _pump(
      tester,
      harness,
      AccountSettingsScreen(checkPrivacyOptions: () async => false),
    );

    expect(find.byKey(const Key('account.privacy')), findsOneWidget);
    expect(find.byKey(_row), findsNothing);
  });

  testWidgets('the row shows where asked and a tap opens the form', (
    tester,
  ) async {
    final AuthHarness harness = _harness();
    addTearDown(harness.dispose);
    int opened = 0;

    await _pump(
      tester,
      harness,
      AccountSettingsScreen(
        checkPrivacyOptions: () async => true,
        openPrivacyOptions: () async {
          opened++;
          return true;
        },
      ),
    );

    expect(find.byKey(_row), findsOneWidget);
    await tester.ensureVisible(find.byKey(_row));
    await tester.tap(find.byKey(_row));
    await tester.pump();

    expect(opened, 1);
  });

  testWidgets('a failing check leaves the page without the row', (
    tester,
  ) async {
    final AuthHarness harness = _harness();
    addTearDown(harness.dispose);

    await _pump(
      tester,
      harness,
      AccountSettingsScreen(
        checkPrivacyOptions: () async => throw StateError('no plugin'),
      ),
    );

    expect(find.byKey(const Key('accountSettings.title')), findsOneWidget);
    expect(find.byKey(_row), findsNothing);
  });

  testWidgets('without the plugin, as in every test, the row stays hidden', (
    tester,
  ) async {
    final AuthHarness harness = _harness();
    addTearDown(harness.dispose);

    await _pump(tester, harness, const AccountSettingsScreen());

    expect(find.byKey(const Key('accountSettings.title')), findsOneWidget);
    expect(find.byKey(_row), findsNothing);
  });
}
