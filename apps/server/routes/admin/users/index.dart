import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/admin_dto_mapper.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// `GET /admin/users` — browse platform users by an optional email-contains
/// `search`. An owner seat reads the e-mail in full and searches it by a
/// part; any other admin gets it masked and finds an account by the whole
/// address only (R4, decision d5). Admin-only (gate inside `ListUsers`).
/// `?limit=` clamps
/// server-side. Returns [UserListDto] (`200`); empty `users` is legitimate.
/// `405` on any non-GET method.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();
  final query = context.request.uri.queryParameters;
  final rawLimit = query['limit'];
  final limit = rawLimit == null ? null : int.tryParse(rawLimit);

  final result = await root.listUsers(
    principal: principal,
    search: query['search'],
    limit: limit,
  );

  // R4 (d5): only an owner seat reads other accounts' e-mail in full.
  // NKSEC06D_03
  final fullEmail =
      result is Ok<List<User>> &&
      await root.adminEmailAccess.mayReadFull(principal);

  return switch (result) {
    Ok<List<User>>(:final value) => Response.json(
      body: userListJson(value, fullEmail: fullEmail),
    ),
    Err<List<User>>(:final error) => errorResponse(error),
  };
}
