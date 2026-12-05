// NK417c_03
import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/json_body.dart';
import 'package:server/http/owner_week_dto_mapper.dart';
import 'package:shared/shared.dart';

/// `POST /owner/weeks/{week}/crown` -- the owner crowns a week that is over
/// and has no champion yet (script 417c). Body: `{"user_id": "...",
/// "reason": "..."}`. Answers the week as the owner reads it, with the new
/// champion.
///
/// Like the month's, a crowned week is final (`409 week.already_crowned`),
/// and only a player level with the first of the week's board may be crowned
/// (`409 week.not_first`; one who did not play, `409
/// week.player_not_in_week`). The reason is mandatory, 1 to 500 characters
/// (`400 week.reason_required`, `400 week.reason_too_long`). A week not over
/// is `409 week.not_over`, one not opened `400 week.not_started`. Nothing
/// here reads the `week_crowning` switch: it stops the server's crowning
/// only. Behind the owner gate; `409 admin.owner_only` from the use case
/// too. `503 weeks.unavailable` where the use case is not wired. `405` on
/// any method but POST.
Future<Response> onRequest(RequestContext context, String week) async {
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
  final bodyResult = await readJsonObject(context.request);
  if (bodyResult is Err<Map<String, Object?>>) {
    return errorResponse(bodyResult.error);
  }
  final body = (bodyResult as Ok<Map<String, Object?>>).value;

  // A missing player is refused by the use case as malformed, not guessed.
  final result = await weeks.crown(
    principal: context.read<AuthenticatedUser>(),
    week: week,
    userId: OwnerWeekCrownDto.userIdOf(body) ?? '',
    reason: OwnerWeekCrownDto.reasonOf(body),
  );
  return switch (result) {
    Ok<OwnerWeekDetail>(:final value) => Response.json(
      body: ownerWeekDetailToDto(value).toJson(),
    ),
    Err<OwnerWeekDetail>(:final error) => errorResponse(error),
  };
}
