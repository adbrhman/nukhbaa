/// A malformed email (`name@gmailcom`) is refused on the register form
/// before any request leaves the phone. Through the real [SessionGate] over
/// the auth harness's fake server.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/auth/session_gate.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

void main() {
  testWidgets('an email without a real domain is refused before any request', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final List<Map<String, Object?>> registers = <Map<String, Object?>>[];
    final harness = buildAuthHarness((http.Request request) async {
      if (request.url.path == '/auth/register') {
        registers.add(jsonDecode(request.body) as Map<String, Object?>);
      }
      return okMe(sampleUser);
    });
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const SessionGate(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signIn.tabRegister')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('signIn.nameField')), 'محمد');
    await tester.enterText(
      find.byKey(const Key('signIn.familyNameField')),
      'العماري',
    );
    await tester.enterText(
      find.byKey(const Key('signIn.emailField')),
      'abdulrhman@gmailcom',
    );
    await tester.enterText(
      find.byKey(const Key('signIn.passwordField')),
      'secret-123',
    );
    await tester.enterText(
      find.byKey(const Key('signIn.confirmPasswordField')),
      'secret-123',
    );
    await tester.ensureVisible(find.byKey(const Key('consent.box')));
    await tester.tap(find.byKey(const Key('consent.box')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('signIn.submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signIn.submit')));
    await tester.pumpAndSettle();

    expect(registers, isEmpty);
    expect(
      find.text(
        'البريد الإلكتروني غير صحيح. تأكد من كتابته، مثل: name@example.com',
      ),
      findsOneWidget,
    );
  });
}
