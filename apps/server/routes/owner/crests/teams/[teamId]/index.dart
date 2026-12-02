import 'dart:io';
import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/bounded_body.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// `POST /owner/crests/teams/{teamId}` -- the owner seat alone gives one
/// team a crest, from the owner's page (`UploadTeamCrest`, script 397b,
/// migration 0230; the route is script 399b). A second upload for the same
/// team replaces the first. The body is the PNG's bytes, raw, like
/// `POST /me/avatar`: no JSON, no base64. Answers the new file's path,
/// `teams/<id>.<8 hex>.png`; the app finds the file's address in
/// `GET /crests` (`teams`) at its next start.
///
/// Anyone but an owner seat gets the owner gate's `404` (the whole `/owner`
/// subtree, script 287); the use case refuses again (`409
/// admin.owner_only`) so the rule does not rest on the gate alone. A body
/// that is not a PNG is `400 crest.not_png`, one over 256 KB `400
/// crest.too_large` (never read past the cap), an id that is not a UUID
/// `400`, and a team that does not exist `409 crest.team_not_found`. `405`
/// on any other method.
Future<Response> onRequest(RequestContext context, String teamId) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }
  final root = await context.read<Future<CompositionRoot>>();
  final upload = root.uploadTeamCrest;
  if (upload == null) {
    return errorResponse(
      const AppError.transient(
        'crests.unavailable',
        'The crests are unavailable',
      ),
    );
  }
  final Uint8List? bytes;
  try {
    bytes = await readBoundedBytes(context.request, UploadTeamCrest.maxBytes);
  } on Object {
    return errorResponse(
      const AppError.validation(
        'crest.unreadable',
        'تعذّرت قراءة بيانات الصورة',
      ),
    );
  }
  if (bytes == null) {
    return errorResponse(
      const AppError.validation('crest.too_large', 'حجم الشعار فوق 256 ك.ب.'),
    );
  }
  final result = await upload(
    principal: context.read<AuthenticatedUser>(),
    teamId: teamId,
    bytes: bytes,
  );
  return switch (result) {
    Ok<String>(:final value) => Response.json(body: {'path': value}),
    Err<String>(:final error) => errorResponse(error),
  };
}
