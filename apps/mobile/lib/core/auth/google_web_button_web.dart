import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:shared/shared.dart';

import 'google_id_token_source.dart';
import 'google_web_button.dart';

/// The web build's button, over `google_sign_in_web`.
GoogleWebButton? createGoogleWebButton() => _PluginGoogleWebButton();

const AppError _failed = AppError.transient(
  'auth.google_failed',
  'تعذّر الدخول بحساب Google. حاول مرة أخرى.',
);

final class _PluginGoogleWebButton implements GoogleWebButton {
  /// `initialize` must run exactly once per page.
  static Future<void>? _initialized;

  @override
  Stream<Result<String>> get idTokens =>
      GoogleSignIn.instance.authenticationEvents.transform(
        StreamTransformer<
          GoogleSignInAuthenticationEvent,
          Result<String>
        >.fromHandlers(
          handleData: (event, sink) {
            if (event is GoogleSignInAuthenticationEventSignIn) {
              final String? token = event.user.authentication.idToken;
              sink.add(
                token == null || token.isEmpty
                    ? const Result<String>.err(_failed)
                    : Result<String>.ok(token),
              );
            }
          },
          handleError: (cause, stackTrace, sink) {
            if (cause is GoogleSignInException &&
                cause.code == GoogleSignInExceptionCode.canceled) {
              return;
            }
            sink.add(const Result<String>.err(_failed));
          },
        ),
      );

  @override
  Future<Result<void>> prepare() async {
    try {
      // The web takes `clientId`; it refuses `serverClientId`. It is the same
      // Web client, so the server sees the same audience as from Android.
      await (_initialized ??= GoogleSignIn.instance.initialize(
        clientId: googleServerClientId,
      ));
      return const Result<void>.ok(null);
    } on Object {
      return const Result<void>.err(_failed);
    }
  }

  @override
  Widget build(double width) => web.renderButton(
    configuration: web.GSIButtonConfiguration(
      theme: web.GSIButtonTheme.filledBlue,
      size: web.GSIButtonSize.large,
      text: web.GSIButtonText.continueWith,
      minimumWidth: width,
      locale: 'ar',
    ),
  );
}
