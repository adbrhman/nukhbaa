import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// `GET /admin/h2h/inactive` -- the group of the absent and the registered
/// who never predicted (NK388, decided by the owner on 2026-11-30): the
/// players of the month who left their seat for absence and have not come
/// back, then the accounts registered a week ago or more with no
/// prediction at all, each with its days. It plays no round.
///
/// Admin only: the gate lives in the use-case; a non-admin is `401`.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }
  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();

  final result = await root.listH2hInactive(principal: principal);

  return switch (result) {
    Ok<List<H2hInactivePlayer>>(:final value) => Response.json(
      body: H2hInactiveListDto(
        players: [
          for (final p in value)
            H2hInactivePlayerDto(
              userId: p.userId.value,
              displayName: p.displayName,
              kind: p.kind.wireName,
              days: p.days,
            ),
        ],
      ).toJson(),
    ),
    Err<List<H2hInactivePlayer>>(:final error) => errorResponse(error),
  };
}
