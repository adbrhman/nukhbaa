// NK417c_01
import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/owner_week_dto_mapper.dart';
import 'package:shared/shared.dart';

/// `GET /owner/weeks` -- the owners' list of the weekly contest (script
/// 417c): the latest twelve weeks, the current one first, each with its
/// standing champion and podium. Read only.
///
/// Behind the owner gate (`routes/owner/_middleware.dart`): anyone but an
/// owner seat gets the `404` of a path with no route. The use case refuses
/// again (`409 admin.owner_only`) so the rule does not rest on the gate
/// alone. `503 weeks.unavailable` where the use case is not wired. `405` on
/// any method but GET.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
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
  final result = await weeks.list(principal: context.read<AuthenticatedUser>());
  return switch (result) {
    Ok<List<OwnerWeekSummary>>(:final value) => Response.json(
      body: ownerWeeksToDto(value).toJson(),
    ),
    Err<List<OwnerWeekSummary>>(:final error) => errorResponse(error),
  };
}
