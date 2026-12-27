/// The web's Google sign-in (NKgac02): the app's own button leaves for Google,
/// and the token the page comes back with signs in, through the real
/// [SessionController] and [SessionGate].
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/auth/google_id_token_source.dart';
import 'package:mobile/core/auth/google_redirect.dart';
import 'package:mobile/core/auth/google_web_redirect.dart';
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

final class _FakeRedirect implements GoogleWebRedirect {
  _FakeRedirect([this._returned]);

  GoogleReturn? _returned;
  int starts = 0;

  @override
  Future<Result<void>> start() async {
    starts++;
    return const Result<void>.ok(null);
  }

  @override
  GoogleReturn? take() {
    final GoogleReturn? returned = _returned;
    _returned = null;
    return returned;
  }
}

Future<http.Response> _server(http.Request request) async {
  if (request.url.path == '/auth/google') {
    expect(jsonDecode(request.body), {
      'id_token': 'google-id-token',
      'nonce': 'raw-nonce',
    });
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

Future<AuthHarness> _pump(WidgetTester tester, _FakeRedirect redirect) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final harness = buildAuthHarness(_server, googleIdTokenSource: _NoPicker());
  addTearDown(harness.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        googleWebRedirectProvider.overrideWithValue(redirect),
      ],
      child: MaterialApp(
        home: const SessionGate(),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

bool _calledGoogle(AuthHarness harness) => harness.captured.any(
  (captured) => captured.request.url.path == '/auth/google',
);

void main() {
  testWidgets('the web form shows the app button, G on the right', (
    tester,
  ) async {
    final redirect = _FakeRedirect();
    final AuthHarness harness = await _pump(tester, redirect);

    final Finder button = find.byKey(const Key('signIn.google'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    final Finder label = find.text('المتابعة بحساب Google');
    expect(
      tester.getCenter(find.byIcon(Icons.g_mobiledata_rounded)).dx,
      greaterThan(tester.getCenter(label).dx),
    );

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(redirect.starts, 1);
    expect(_calledGoogle(harness), isFalse);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('coming back with a token signs in with its nonce', (
    tester,
  ) async {
    final AuthHarness harness = await _pump(
      tester,
      _FakeRedirect((idToken: 'google-id-token', nonce: 'raw-nonce')),
    );

    expect(_calledGoogle(harness), isTrue);
    expect(find.byType(NukhbaaShell), findsOneWidget);
  });

  test('the request asks for an ID token with the hashed nonce', () {
    final Uri uri = googleAuthorizeUri(
      clientId: googleServerClientId,
      redirectUri: Uri.parse('https://nukhbaa.app/nukhbaa/'),
      hashedNonce: 'abc',
      state: 's1',
    );

    expect(uri.host, 'accounts.google.com');
    expect(uri.queryParameters['redirect_uri'], 'https://nukhbaa.app/nukhbaa/');
    expect(uri.queryParameters['response_type'], 'id_token');
    expect(uri.queryParameters['nonce'], 'abc');
    expect(uri.queryParameters['state'], 's1');
  });

  test('only the answer to this request yields a token', () {
    expect(googleIdTokenFrom('state=s1&id_token=t', state: 's1'), 't');
    expect(googleIdTokenFrom('state=s2&id_token=t', state: 's1'), isNull);
    expect(
      googleIdTokenFrom('error=access_denied&state=s1', state: 's1'),
      isNull,
    );
    expect(googleIdTokenFrom('/reset', state: 's1'), isNull);
  });
}
