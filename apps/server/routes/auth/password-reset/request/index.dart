import 'dart:io';

import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/json_body.dart';
import 'package:server/http/rate_limit.dart';
import 'package:shared/shared.dart';

/// POST /auth/password-reset/request.
///
/// A valid request returns a generic acknowledgement so the endpoint does not
/// reveal whether an account exists.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final bodyResult = await readJsonObject(context.request);

  return switch (bodyResult) {
    Err<Map<String, Object?>>(:final error) => errorResponse(error),
    Ok<Map<String, Object?>>(:final value) => _handle(context, value),
  };
}

Future<Response> _handle(
  RequestContext context,
  Map<String, Object?> body,
) async {
  final emailResult = requireString(body, 'email');

  if (emailResult is Err<String>) {
    return errorResponse(emailResult.error);
  }

  final email = (emailResult as Ok<String>).value.trim();

  if (email.isEmpty || !email.contains('@')) {
    return errorResponse(
      const AppError.validation(
        'auth.email_invalid',
        'Please enter a valid email address.',
      ),
    );
  }

  final limited = limitAuthAttempt(
    AuthAttempt.passwordReset,
    email,
    address: clientAddress(context.request.headers),
  );
  if (limited != null) {
    return limited;
  }

  final root = await context.read<Future<CompositionRoot>>();

  final result = await root.requestPasswordReset(email: email);

  return switch (result) {
    Ok<void>() => Response.json(
      body: const PasswordResetResponseDto(success: true).toJson(),
    ),
    Err<void>(:final error) => _refusal(error),
  };
}

/// The answer to a failed request.
///
/// GoTrue refuses a second reset e-mail for the same address within a minute
/// and answers 429; this server maps that to `auth.rate_limited`, a
/// `transient` error that used to be answered 503 and kept in the error log
/// (EMY2) although the player had only asked twice. It is answered 429 with
/// `Retry-After`, like this route's own limit, which the error log does not
/// keep. The app shows `auth.rate_limited` and `request.rate_limited` with the
/// same words, so no installed app changes. Every other failure keeps its
/// status.
Response _refusal(AppError error) {
  if (error.code == 'auth.rate_limited') {
    return tooManyRequests(_goTrueResetInterval);
  }
  return errorResponse(error);
}

/// The wait announced for a second reset e-mail: the minute the app already
/// tells the player to wait.
const Duration _goTrueResetInterval = Duration(minutes: 1);
