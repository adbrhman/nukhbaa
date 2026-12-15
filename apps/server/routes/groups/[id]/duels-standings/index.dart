import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/group_duel_dto_mapper.dart';
import 'package:shared/shared.dart';

// NKsqd08e
/// `GET /groups/{id}/duels-standings` -- the standings of one cycle of a
/// `duels` group: league points (3 for a win, 1 for a draw), then wins, then
/// daily points, counted by the server from the stored results
/// (`GetGroupDuelStandings`, sqd08e), with `?cycle=` naming a cycle and its
/// absence meaning the newest.
///
/// A cycle that does not exist (the group has played none, the number is
/// beyond the newest, or the group does not play duels) is a legitimate
/// `200` with a JSON `null` body -- the same "no existence oracle" philosophy
/// as `GET /competitions/{id}/seasons/current`. A `?cycle=` below 1 is
/// `400 group_duel.cycle_malformed`.
///
/// Only a member of the group reads it: otherwise `401 group.not_a_member`,
/// the same answer whether or not the group exists. `503
/// group_duels.unavailable` where the use case is not wired. The `/groups`
/// subtree is behind `bearerAuth`; `405` on any non-GET method.
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final getStandings = root.getGroupDuelStandings;
  if (getStandings == null) {
    return errorResponse(
      const AppError.transient(
        'group_duels.unavailable',
        'The group duels are unavailable',
      ),
    );
  }

  final String? rawCycle = context.request.uri.queryParameters['cycle'];
  final int? cycleNo = rawCycle == null ? null : int.tryParse(rawCycle.trim());

  final result = await getStandings(
    principal: context.read<AuthenticatedUser>(),
    groupId: id,
    cycleNo: cycleNo,
  );
  return switch (result) {
    Ok<GroupDuelStandingsView?>(:final value) =>
      value == null
          ? Response(
              statusCode: HttpStatus.ok,
              body: 'null',
              headers: const {'content-type': 'application/json'},
            )
          : Response.json(body: duelStandingsToDto(value).toJson()),
    Err<GroupDuelStandingsView?>(:final error) => errorResponse(error),
  };
}
