// NK417c_04
import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/bounded_body.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/owner_week_dto_mapper.dart';
import 'package:shared/shared.dart';

/// `POST /owner/weeks/{week}/photos/{userId}` -- sets or replaces the
/// celebration picture of the champion or a podium place of a week (script
/// 417c), the month's picture route for the week. The body is the image
/// bytes, named by `Content-Type`, exactly like `POST /me/avatar`: the same
/// rules (512 KB, JPEG / PNG / WEBP). Answers the week as the owner reads
/// it; a player with no standing place in the week is `409
/// week.place_not_found`.
///
/// Behind the owner gate; `409 admin.owner_only` from the use case too.
/// `503 weeks.unavailable` where the use case is not wired. `405` on any
/// method but POST.
Future<Response> onRequest(
  RequestContext context,
  String week,
  String userId,
) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }
  final root = await context.read<Future<CompositionRoot>>();
  final weeks = root.ownerWeeks;
  if (weeks == null) {
    return errorResponse(
      const AppError.transient(
        'weeks.unavailable',
        'The weekly contest is unavailable',
      ),
    );
  }

  final mime = context.request.headers[HttpHeaders.contentTypeHeader]
      ?.split(';')
      .first
      .trim()
      .toLowerCase();
  if (mime == null || mime.isEmpty) {
    return errorResponse(
      const AppError.validation(
        'identity.avatar_mime_missing',
        'يجب تحديد نوع الصورة في ترويسة Content-Type',
      ),
    );
  }

  final List<int>? bytes;
  try {
    bytes = await readBoundedBytes(context.request, User.maxAvatarBytes);
  } on Object {
    return errorResponse(
      const AppError.validation(
        'identity.avatar_unreadable',
        'تعذّرت قراءة بيانات الصورة',
      ),
    );
  }

  // Never more than the size limit is read: a larger upload is refused
  // before the rest of it is buffered.
  if (bytes == null) {
    return errorResponse(avatarTooLarge(mime));
  }

  final result = await weeks.setPhoto(
    principal: context.read<AuthenticatedUser>(),
    week: week,
    userId: userId,
    bytes: bytes,
    mime: mime,
  );
  return switch (result) {
    Ok<OwnerWeekDetail>(:final value) => Response.json(
      body: ownerWeekDetailToDto(value).toJson(),
    ),
    Err<OwnerWeekDetail>(:final error) => errorResponse(error),
  };
}
