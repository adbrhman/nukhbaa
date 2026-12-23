import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/json_body.dart';
import 'package:shared/shared.dart';

// NK451b
/// The league points the owner adds to moved players (`OwnerH2hPoints`),
/// an owner seat alone: anyone else gets the owner gate's `404`.
///
/// `GET /owner/h2h-points?month=2027-01-01` lists the moved players and the
/// additions. `POST` adds; body `{"month": "2027-01-01", "user_id": "<id>",
/// "points": 3, "reason": "..."}` answers `{"added": true}`. `405` on any
/// other method.
Future<Response> onRequest(RequestContext context) async {
  final method = context.request.method;
  if (method != HttpMethod.get && method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();
  final desk = root.ownerH2hPoints;
  if (desk == null) {
    return errorResponse(
      const AppError.transient(
        'h2h.points_unavailable',
        'The points are unavailable',
      ),
    );
  }

  if (method == HttpMethod.get) {
    final listed = await desk.list(
      principal: principal,
      month: context.request.uri.queryParameters['month'],
    );
    return switch (listed) {
      Ok<OwnerH2hPointsSheet>(:final value) => Response.json(
        body: {
          'players': [
            for (final player in value.players)
              {
                'user_id': player.userId.value,
                'email': player.email,
                'display_name': player.displayName,
              },
          ],
          'entries': [
            for (final entry in value.entries)
              {
                'user_id': entry.userId.value,
                'points': entry.points,
                'reason': entry.reason,
                'created_at': entry.createdAt.toIso8601String(),
              },
          ],
        },
      ),
      Err<OwnerH2hPointsSheet>(:final error) => errorResponse(error),
    };
  }

  final bodyResult = await readJsonObject(context.request);
  if (bodyResult is Err<Map<String, Object?>>) {
    return errorResponse(bodyResult.error);
  }
  final body = (bodyResult as Ok<Map<String, Object?>>).value;
  final month = body['month'];
  final userId = body['user_id'];
  final points = body['points'];
  final reason = body['reason'];
  final result = await desk.add(
    principal: principal,
    month: month is String ? month : null,
    userId: userId is String ? userId : null,
    points: points is int ? points : null,
    reason: reason is String ? reason : null,
  );
  return switch (result) {
    Ok<void>() => Response.json(body: {'added': true}),
    Err<void>(:final error) => errorResponse(error),
  };
}
