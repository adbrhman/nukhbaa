/// The app's Google button (NKgac01): a Google sign-in is remembered by name
/// and e-mail, and the next sign-in form offers it, through the real
/// [SessionController] and [SessionGate].
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/auth/google_id_token_source.dart';
import 'package:mobile/core/auth/remembered_google_account.dart';
import 'package:mobile/features/auth/google_continue_button.dart';
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/auth/session_gate.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:shared/shared.dart';

import '../../support/auth_harness.dart';

/// A token shaped like Google's, carrying [claims].
String _token(Map<String, Object?> claims) =>
    'h.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}.s';

final class _FakeGoogle implements GoogleIdTokenSource {
  _FakeGoogle(this.token);

  final String token;

  @override
  bool get isSupported => true;

  @override
  Future<Result<String?>> pickIdToken() async => Result.ok(token);
}

const RememberedGoogleAccount _known = RememberedGoogleAccount(
  name: 'عبدالرحمن',
  email: 'a.very.long.address.indeed@example.com',
);

Future<http.Response> _server(http.Request request) async {
  if (request.url.path == '/auth/google') {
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

void main() {
  test('a Google sign-in keeps the first name and the e-mail', () async {
    final store = InMemoryRememberedGoogleAccountStore();
    final harness = buildAuthHarness(
      _server,
      googleIdTokenSource: _FakeGoogle(
        _token({
          'email': 'a@example.com',
          'given_name': 'عبدالرحمن',
          'name': 'عبدالرحمن محمد',
        }),
      ),
      rememberedGoogle: store,
    );
    addTearDown(harness.dispose);
    await harness.container.read(sessionControllerProvider.future);

    await harness.container
        .read(sessionControllerProvider.notifier)
        .signInWithGoogle();

    expect(store.account?.name, 'عبدالرحمن');
    expect(store.account?.email, 'a@example.com');
  });

  test('a token without claims is not remembered', () {
    expect(RememberedGoogleAccount.fromIdToken('google-id-token'), isNull);
    expect(RememberedGoogleAccount.fromIdToken('a.!!!!.c'), isNull);
    expect(RememberedGoogleAccount.fromIdToken(_token({})), isNull);
  });

  testWidgets('the sign-in form names the remembered account', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final harness = buildAuthHarness(
      _server,
      googleIdTokenSource: _FakeGoogle('x'),
      rememberedGoogle: InMemoryRememberedGoogleAccountStore(_known),
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          home: const SessionGate(),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('المواصلة باسم عبدالرحمن'), findsOneWidget);
    expect(find.text(_known.email), findsOneWidget);
  });

  testWidgets('a narrow button at text x2 does not overflow', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 260,
                child: GoogleContinueButton(account: _known, onPressed: () {}),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
