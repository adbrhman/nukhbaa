/// Script 382 (2026-11-30): some players did not know the sign-in screen's
/// second tab opens a NEW account and took it for signing in to the one they
/// had, so it reads "تسجيل جديد". Through the real [SessionGate] over the
/// auth harness's fake server, at normal text and at text x2 on a 360px phone.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/auth/session_gate.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

Future<void> _open(
  WidgetTester tester, {
  required Size size,
  required double textScale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final harness = buildAuthHarness(
    (http.Request request) async => okMe(sampleUser),
  );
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
}

void main() {
  testWidgets('the second tab says it is a new registration', (tester) async {
    await _open(tester, size: const Size(360, 800), textScale: 1);

    expect(
      find.descendant(
        of: find.byKey(const Key('signIn.tabRegister')),
        matching: find.text('تسجيل جديد'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('signIn.tabLogin')),
        matching: find.text('دخول'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the longer label still fits at text x2 on a 360px phone', (
    tester,
  ) async {
    await _open(tester, size: const Size(360, 2400), textScale: 2);

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byKey(const Key('signIn.tabRegister')),
        matching: find.text('تسجيل جديد'),
      ),
      findsOneWidget,
    );
  });
}
