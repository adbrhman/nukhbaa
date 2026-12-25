/// The web build's Google button (NKgsw01) through the real [SessionGate],
/// with the rendered button faked.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/auth/google_id_token_source.dart';
import 'package:mobile/core/auth/google_web_button.dart';
import 'package:mobile/features/auth/nukhbaa_shell.dart';
import 'package:mobile/features/auth/session_gate.dart';
import 'package:mobile/features/auth/sign_in_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:shared/shared.dart';

import '../../support/auth_harness.dart';

/// The web build has no account picker to call.
final class _NoPicker implements GoogleIdTokenSource {
  @override
  bool get isSupported => false;

  @override
  Future<Result<String?>> pickIdToken() async => const Result.ok(null);
}

final class _FakeButton implements GoogleWebButton {
  final StreamController<Result<String>> tokens =
      StreamController<Result<String>>.broadcast();

  @override
  Stream<Result<String>> get idTokens => tokens.stream;

  @override
  Future<Result<void>> prepare() async => const Result<void>.ok(null);

  @override
  Widget build(double width) =>
      SizedBox(key: const Key('fake.google'), width: width, height: 40);
}

Future<http.Response> _server(http.Request request) async {
  if (request.url.path == '/auth/google') {
    expect(jsonDecode(request.body), {'id_token': 'google-id-token'});
    return http.Response(
      jsonEncode({
        'schema_version': 1,
        'access_token': 'g-access',
        'refresh_token': 'g-refresh',
      }),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
  return okMe(sampleUser);
}

Future<(AuthHarness, _FakeButton)> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final _FakeButton button = _FakeButton();
  addTearDown(button.tokens.close);
  final harness = buildAuthHarness(_server, googleIdTokenSource: _NoPicker());
  addTearDown(harness.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        googleWebButtonProvider.overrideWithValue(button),
      ],
      child: MaterialApp(
        home: const SessionGate(),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (harness, button);
}

bool _calledGoogle(AuthHarness harness) => harness.captured.any(
  (captured) => captured.request.url.path == '/auth/google',
);

void main() {
  testWidgets('the web form shows Google\'s button; its token signs in', (
    tester,
  ) async {
    final (AuthHarness harness, _FakeButton button) = await _pump(tester);

    expect(find.byKey(const Key('fake.google')), findsOneWidget);
    expect(find.byKey(const Key('signIn.google')), findsNothing);

    button.tokens.add(const Result<String>.ok('google-id-token'));
    await tester.pumpAndSettle();

    expect(_calledGoogle(harness), isTrue);
    expect(find.byType(NukhbaaShell), findsOneWidget);
  });

  testWidgets('a failed web sign-in stays on the form, with no request', (
    tester,
  ) async {
    final (AuthHarness harness, _FakeButton button) = await _pump(tester);

    button.tokens.add(
      const Result<String>.err(
        AppError.transient('auth.google_failed', 'تعذّر الدخول بحساب Google.'),
      ),
    );
    await tester.pumpAndSettle();

    expect(_calledGoogle(harness), isFalse);
    expect(find.byType(SignInScreen), findsOneWidget);
  });
}
