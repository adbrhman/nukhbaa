// NK417c_02
import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/owner_week_dto_mapper.dart';
import 'package:shared/shared.dart';

/// `GET /owner/weeks/{week}` -- one week as the owner reads it before he
/// crowns it (script 417c): its state (matches still to come, postponed
/// ones, points not all in), its standing champion and every crowning, its
/// podium, the top of its board and how many of them are level for the
/// crown. `{week}` is the week's Monday, `YYYY-MM-DD`. Read only.
///
/// A start that is not that shape is `400 week.start_malformed`, not a
/// Monday `400 week.not_monday`, a week that has not opened `400
/// week.not_started`. Behind the owner gate; `409 admin.owner_only` from the
/// use case too. `503 weeks.unavailable` where the use case is not wired.
/// `405` on any method but GET.
Future<Response> onRequest(RequestContext context, String week) async {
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
  final result = await weeks.get(
    principal: context.read<AuthenticatedUser>(),
    week: week,
  );
  return switch (result) {
    Ok<OwnerWeekDetail>(:final value) => Response.json(
      body: ownerWeekDetailToDto(value).toJson(),
    ),
    Err<OwnerWeekDetail>(:final error) => errorResponse(error),
  };
}
