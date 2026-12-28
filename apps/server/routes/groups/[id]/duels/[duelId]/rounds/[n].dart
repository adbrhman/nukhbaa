import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/friend_duel_dto_mapper.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKfdl26b3c
/// `GET /groups/{id}/duels/{duelId}/rounds/{n}` -- one round of a friend duel
/// room, fixture by fixture, as a `FriendDuelRoundDto` (`GetFriendDuelRound`).
///
/// Only a player of the room reads its rounds, and only the finalists read
/// the final. The opponent's pick of a fixture is sent once that fixture has
/// kicked off by the server clock; nothing is computed on the client.
///
/// A team room answers with a `FriendDuelTeamRoundDto` instead: the room is
/// read once and its mode picks the reading (`GetFriendDuelRound.callAny`),
/// so the same path serves both modes (tmd09d6c).
///
/// A room of another group than the one in the path is
/// `friend_duel.not_found`, as its page is. While the owners' `friend_duels`
/// switch is off the read is refused (`409` `friend_duels.paused`).
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
  String n,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final getRound = root.getFriendDuelRound;
  if (getRound == null) {
    return errorResponse(
      const AppError.transient(
        'friend_duels.unavailable',
        'The friend duel rooms are unavailable',
      ),
    );
  }

  final stopped = await ownerSwitchStop(
    root,
    OwnerSwitch.friendDuels,
    player: context.read<AuthenticatedUser>().userId,
  );
  if (stopped != null) {
    return stopped;
  }

  final round = int.tryParse(n);
  if (round == null || '$round' != n) {
    return errorResponse(
      const AppError.validation(
        'friend_duel.round_invalid',
        'The round is not a round of this room',
      ),
    );
  }

  final principal = context.read<AuthenticatedUser>();
  final read = await getRound.callAny(
    principal: principal,
    duelId: duelId,
    round: round,
  );
  if (read is Err<FriendDuelAnyRound>) {
    return errorResponse(read.error);
  }
  final (groupId, body) = switch ((read as Ok<FriendDuelAnyRound>).value) {
    FriendDuelSoloRound(:final picks) => (
      picks.groupId,
      friendDuelRoundToDto(picks).toJson(),
    ),
    FriendDuelTeamsRound(:final picks) => (
      picks.groupId,
      friendDuelTeamRoundToDto(picks).toJson(),
    ),
  };

  if (groupId.value.toLowerCase() != id.toLowerCase()) {
    return errorResponse(
      const AppError.invariant(
        'friend_duel.not_found',
        'There is no such room',
      ),
    );
  }

  return Response.json(body: body);
}
