import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/group_duel_dto_mapper.dart';
import 'package:shared/shared.dart';

// NKsqd08e
/// `GET /groups/{id}/duels-day/{day}` -- the duels of one written day of a
/// `duels` group: who met whom, the points each scored that day and how each
/// duel ended, exactly as stored when the day was decided
/// (`GetGroupDuelDay`, sqd08e). [day] is a Riyadh day written `YYYY-MM-DD`.
///
/// A day not written yet (not over, never decided), or a group that does not
/// play duels, is a legitimate `200` with a JSON `null` body -- the same "no
/// existence oracle" philosophy as `GET /competitions/{id}/seasons/current`,
/// not the "owned resource" philosophy of a `404`-returning read. A
/// cancelled day comes back with no duels and no number, exactly as it was
/// written.
///
/// Only a member of the group reads it: otherwise `401 group.not_a_member`,
/// the same answer whether or not the group exists. A malformed day is
/// `400 group_duel.day_malformed`. `503 group_duels.unavailable` where the
/// use case is not wired. The `/groups` subtree is behind `bearerAuth`;
/// `405` on any non-GET method.
Future<Response> onRequest(
  RequestContext context,
  String id,
  String day,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final getDay = root.getGroupDuelDay;
  if (getDay == null) {
    return errorResponse(
      const AppError.transient(
        'group_duels.unavailable',
        'The group duels are unavailable',
      ),
    );
  }

  final result = await getDay(
    principal: context.read<AuthenticatedUser>(),
    groupId: id,
    day: day,
    // NKsqd10n3: asked for by builds that know how to draw it.
    upcoming: context.request.uri.queryParameters['upcoming'] == '1',
  );
  return switch (result) {
    Ok<GroupDuelDayView?>(:final value) =>
      value == null
          ? Response(
              statusCode: HttpStatus.ok,
              body: 'null',
              headers: const {'content-type': 'application/json'},
            )
          : Response.json(body: duelDayToDto(value).toJson()),
    Err<GroupDuelDayView?>(:final error) => errorResponse(error),
  };
}
