import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// POST /auth/register -- closed (NKsgn02a): a new account is made by Google
/// only (`/auth/google`), which proves the address exists and is the
/// caller's. Nothing is read and GoTrue is not called; old builds show the
/// message as it is. The "Before User Created" hook (0257) is what stops a
/// call that goes to GoTrue directly.
Response onRequest(RequestContext context) {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }
  return errorResponse(
    const AppError.validation(
      'auth.google_required',
      // Arabic, so every installed app shows it as it is.
      'التسجيل الجديد بحساب Google فقط. اضغط «المتابعة بحساب Google».',
    ),
  );
}
