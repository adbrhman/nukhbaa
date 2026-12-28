import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

/// `GET /admin/result-exceptions` -- the matches the results sync left for an
/// admin, with why (plan R04a). Admin only, decided in the use-case. Any
/// other method is `405`.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();
  final list = root.listResultExceptions;
  if (list == null) {
    return errorResponse(
      const AppError.transient(
        'result_exceptions.unavailable',
        'The result exceptions list is unavailable',
      ),
    );
  }

  return switch (list(principal: principal)) {
    Ok<List<ResultException>>(:final value) => Response.json(
      body: ResultExceptionListDto(
        items: [
          for (final entry in value)
            ResultExceptionDto(
              fixtureId: entry.fixtureId,
              reason: entry.reason.name,
              kickoffAt: entry.kickoffAt.toUtc().toIso8601String(),
            ),
        ],
      ).toJson(),
    ),
    Err<List<ResultException>>(:final error) => errorResponse(error),
  };
}
