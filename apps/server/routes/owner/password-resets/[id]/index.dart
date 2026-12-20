import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

// NK439_01
/// `POST /owner/password-resets/{id}` sets a fresh temporary password for
/// the account `{id}` and answers it once (`OwnerResetPassword`, script
/// 439). An owner seat alone: anyone else gets the owner gate's `404`; no
/// owner seat is reset this way (`409 admin.cannot_reset_owner`); an
/// unknown account is `409 admin.user_not_found`; without the Supabase
/// secret key the server answers `503 admin.password_reset_unavailable`.
/// The answer is never cached, and the password is in no log: the owners'
/// audit keeps the method, the path and the status only. `405` on any
/// other method.
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();

  final reset = root.ownerResetPassword;
  if (reset == null) {
    return errorResponse(
      const AppError.transient(
        'admin.password_reset_unavailable',
        'The password reset is unavailable',
      ),
    );
  }
  final result = await reset.reset(principal: principal, targetUserId: id);

  return switch (result) {
    Ok<IssuedTemporaryPassword>(:final value) => Response.json(
      headers: const <String, Object>{
        HttpHeaders.cacheControlHeader: 'no-store',
      },
      body: OwnerPasswordResetDto(
        email: value.email,
        password: value.password,
      ).toJson(),
    ),
    Err<IssuedTemporaryPassword>(:final error) => errorResponse(error),
  };
}
