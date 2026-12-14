import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/week_dto_mapper.dart';
import 'package:shared/shared.dart';

/// The path segment that names the week of the moment, so the app need not
/// work out a Riyadh Monday itself.
const String _currentWeek = 'current';

/// `GET /groups/{id}/week-board/{week}` -- the friends' league of a week: the
/// week's board narrowed to the group's members and ranked among them
/// (`GetGroupWeekBoard`, sqd06), in the week board's own shape. `{week}` is
/// the week's Monday, `YYYY-MM-DD`, or `current` for the week of now. The
/// points are the players' own points in the week, live and partial:
/// whatever has been scored so far.
///
/// Only a member of the group reads it: otherwise `401 group.not_a_member`,
/// the same answer whether or not the group exists. A week that has not
/// started is `400 week.not_started`, a start that is not a real date `400
/// week.start_malformed` and one that is not a Monday `400 week.not_monday`.
/// `503 weeks.unavailable` where the use case is not wired. The `/groups`
/// subtree is behind `bearerAuth`. `405` on any non-GET method.
Future<Response> onRequest(
  RequestContext context,
  String id,
  String week,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final getBoard = root.getGroupWeekBoard;
  if (getBoard == null) {
    return errorResponse(
      const AppError.transient(
        'weeks.unavailable',
        'The weekly contest is unavailable',
      ),
    );
  }

  final DateTime now = DateTime.now().toUtc();
  final result = await getBoard(
    principal: context.read<AuthenticatedUser>(),
    groupId: id,
    now: now,
    start: week == _currentWeek ? null : week,
  );
  return switch (result) {
    Ok<WeekBoard>(:final value) => Response.json(
      body: weekBoardToDto(value, now: now).toJson(),
    ),
    Err<WeekBoard>(:final error) => errorResponse(error),
  };
}
