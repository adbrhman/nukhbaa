import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKfdl19
/// `POST /groups/{id}/duels/{duelId}/leave` -- a player gives up the seat in
/// a room the owner has not approved yet (docs/handoff/friends-duels-plan.md,
/// fdl19; `LeaveFriendDuel`). There is no body: the player is the verified
/// principal.
///
/// It answers `{"left": true}`, not the room's page: a player who also left
/// the group no longer reads the room, so a page read after the departure
/// could fail on a departure that succeeded. The creator cannot leave their
/// own room (`409` `friend_duel.creator_cannot_leave`); they cancel it.
///
/// The use-case decides by the room's own group, so the `{id}` of the path is
/// only checked for its shape here (as in `join`). While the owners'
/// `friend_duels` switch is off it is refused (`409` `friend_duels.paused`).
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final leaveRoom = root.leaveFriendDuel;
  if (leaveRoom == null) {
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

  final group = GroupId.tryParse(id);
  if (group is Err<GroupId>) {
    return errorResponse(group.error);
  }

  final principal = context.read<AuthenticatedUser>();
  final left = await leaveRoom(principal: principal, duelId: duelId);
  if (left is Err<FriendDuel>) {
    return errorResponse(left.error);
  }
  return Response.json(body: const <String, Object?>{'left': true});
}
