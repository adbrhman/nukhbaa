import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/kickoff_window_query.dart';
import 'package:server/http/leaderboard_dto_mapper.dart';
import 'package:shared/shared.dart';

/// `GET /groups/{id}/seasons/{seasonId}/month-board` -- the friends'
/// league: the month's board narrowed to the group's members and ranked
/// among them (`GetGroupMonthBoard`), in the month board's own shape. Only
/// a member of the group reads it: otherwise `401 group.not_a_member`.
///
/// With `from` (inclusive) and `to` (exclusive), ISO-8601, it is the group's
/// day board (sqd07): only the fixtures kicking off inside the window are
/// summed, as on `GET /seasons/{id}/fixture-leaderboard`. Text that is no
/// date, one bound alone or an end not after the start is `400
/// leaderboard.invalid_window`.
///
/// The `/groups` subtree is behind `bearerAuth`. `405` on any non-GET
/// method.
Future<Response> onRequest(
  RequestContext context,
  String id,
  String seasonId,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final window = readKickoffWindow(context.request.uri.queryParameters);
  if (window is Err<KickoffWindowQuery>) {
    return errorResponse(window.error);
  }
  final (:from, :to) = (window as Ok<KickoffWindowQuery>).value;

  final root = await context.read<Future<CompositionRoot>>();
  final principal = context.read<AuthenticatedUser>();

  final result = await root.getGroupMonthBoard(
    principal: principal,
    groupId: id,
    seasonId: seasonId,
    fromUtc: from,
    toUtc: to,
  );

  return switch (result) {
    Ok<FixtureLeaderboard>(:final value) => Response.json(
      body: fixtureLeaderboardToJson(value),
    ),
    Err<FixtureLeaderboard>(:final error) => errorResponse(error),
  };
}
