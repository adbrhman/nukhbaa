/// NKsgn03a: the sign-in screen signs in and nothing else. A new account is
/// made by Google; the rules stay one tap away. Through the real
/// [SessionGate] over the auth harness's fake server.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/auth/rules_screen.dart';
import 'package:mobile/features/auth/session_gate.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

Future<List<String>> _open(
  WidgetTester tester, {
  Size size = const Size(360, 1200),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final List<String> paths = <String>[];
  final harness = buildAuthHarness((http.Request request) async {
    paths.add(request.url.path);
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
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const SessionGate(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return paths;
}

void main() {
  testWidgets('a new player is pointed to Google', (tester) async {
    await _open(tester);

    expect(find.text('حساب جديد؟ تابع بحساب Google'), findsOneWidget);
    expect(find.byKey(const Key('signIn.tabLogin')), findsNothing);
    expect(find.byKey(const Key('signIn.tabRegister')), findsNothing);
  });

  testWidgets('the form fits at text x2 on a 360px phone', (tester) async {
    await _open(tester, size: const Size(360, 2400), textScale: 2);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('signIn.rules')), findsOneWidget);
  });

  testWidgets('the rules open before signing in', (tester) async {
    await _open(tester);

    await tester.ensureVisible(find.byKey(const Key('signIn.rules')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signIn.rules')));
    await tester.pumpAndSettle();

    expect(find.byType(RulesScreen), findsOneWidget);
  });

  testWidgets('an email without a real domain is refused before any request', (
    tester,
  ) async {
    final paths = await _open(tester);

    await tester.enterText(
      find.byKey(const Key('signIn.emailField')),
      'abdulrhman@gmailcom',
    );
    await tester.enterText(
      find.byKey(const Key('signIn.passwordField')),
      'secret-123',
    );
    await tester.ensureVisible(find.byKey(const Key('signIn.submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signIn.submit')));
    await tester.pumpAndSettle();

    expect(paths, isNot(contains('/auth/login')));
    expect(
      find.text(
        'البريد الإلكتروني غير صحيح. تأكد من كتابته، مثل: name@example.com',
      ),
      findsOneWidget,
    );
  });
}
