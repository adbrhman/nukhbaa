import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/json_body.dart';
import 'package:shared/shared.dart';

/// The month's reserves of the head-to-head league (`OwnerH2hReserves`),
/// an owner seat alone: anyone else gets the owner gate's `404`.
///
/// `GET /owner/h2h-reserves?month=2027-01-01` lists them.
/// `POST` adds and `DELETE` removes one; body
/// `{"month": "2027-01-01", "email": "<address>"}`. Both answer
/// `{"changed": true|false}`. `405` on any other method.
// NK451a
Future<Response> onRequest(RequestContext context) async {
  final method = context.request.method;
  if (method != HttpMethod.get &&
      method != HttpMethod.post &&
      method != HttpMethod.delete) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();
  final reserves = root.ownerH2hReserves;
  if (reserves == null) {
    return errorResponse(
      const AppError.transient(
        'h2h.reserves_unavailable',
        'The reserves are unavailable',
      ),
    );
  }

  if (method == HttpMethod.get) {
    final listed = await reserves.list(
      principal: principal,
      month: context.request.uri.queryParameters['month'],
    );
    return switch (listed) {
      Ok<List<H2hReserveEntry>>(:final value) => Response.json(
        body: {
          'reserves': [
            for (final entry in value)
              {
                'user_id': entry.userId.value,
                'email': entry.email,
                'display_name': entry.displayName,
              },
          ],
        },
      ),
      Err<List<H2hReserveEntry>>(:final error) => errorResponse(error),
    };
  }

  final bodyResult = await readJsonObject(context.request);
  if (bodyResult is Err<Map<String, Object?>>) {
    return errorResponse(bodyResult.error);
  }
  final body = (bodyResult as Ok<Map<String, Object?>>).value;
  final month = body['month'];
  final email = body['email'];
  final write = method == HttpMethod.post ? reserves.add : reserves.remove;
  final result = await write(
    principal: principal,
    month: month is String ? month : null,
    email: email is String ? email : null,
  );
  return switch (result) {
    Ok<bool>(:final value) => Response.json(body: {'changed': value}),
    Err<bool>(:final error) => errorResponse(error),
  };
}
