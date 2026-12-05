// NK418c2_01
import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// `GET /weeks/{week}/photos/{userId}` -- the celebration picture of a player
/// crowned (or placed on the podium) in a week (migration 0231), as bytes
/// (script 418c2). `{week}` is the week's Monday, `YYYY-MM-DD`: the URL that
/// `GET /weeks` hands out always carries it, so `current` is not a week here.
///
/// No picture is `404`: the app then shows the player's avatar or initials.
/// A week or a user id that is malformed is `400` (`week.start_malformed`,
/// `week.not_monday`, `identity.user_id_malformed`). Cached for a year and
/// immutable, like the month's: the URL carries `?v=<photo time>`, so a
/// replaced picture is a different URL.
///
/// Any signed-in player (the `/weeks` middleware); any other method is `405`;
/// `503 weeks.unavailable` where the use case is not wired.
Future<Response> onRequest(
  RequestContext context,
  String week,
  String userId,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final readPhoto = root.readWeekChampionPhoto;
  if (readPhoto == null) {
    return errorResponse(
      const AppError.transient(
        'weeks.unavailable',
        'The weekly contest is unavailable',
      ),
    );
  }

  final result = await readPhoto(
    principal: context.read<AuthenticatedUser>(),
    week: week,
    userId: userId,
  );

  return switch (result) {
    Err<StoredAvatar?>(:final error) => errorResponse(error),
    Ok<StoredAvatar?>(:final value) =>
      value == null
          ? Response(statusCode: HttpStatus.notFound)
          : Response.bytes(
              body: value.bytes,
              headers: <String, String>{
                HttpHeaders.contentTypeHeader: value.mime,
                HttpHeaders.cacheControlHeader:
                    'private, max-age=31536000, immutable',
              },
            ),
  };
}
