import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKtmd09c4
/// `DELETE /groups/{id}/duels/{duelId}/teams/{teamId}/members/{userId}` -- a
/// player is taken out of a team, by its leader or by themselves
/// (docs/handoff/friends-duels-plan.md, tmd09c4;
/// `RemoveFriendDuelTeamMember`). There is no body: who asks is the verified
/// principal.
///
/// It answers `{"removed": true}`, not the room's page (plan section 75): a
/// player who also left the group may still take themselves out, and no
/// longer reads the room, so a page read after the departure could fail on a
/// departure that succeeded. For the same reason the route checks no group
/// membership; the use-case decides by the room's own group, and the `{id}`
/// of the path is only checked for its shape here (as in `leave`).
///
/// While the owners' `friend_duels` switch is off it is refused (`409`
/// `friend_duels.paused`).
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
  String teamId,
  String userId,
) async {
  if (context.request.method != HttpMethod.delete) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final removeMember = root.removeFriendDuelTeamMember;
  if (removeMember == null) {
    return errorResponse(
      const AppError.transient(
        'friend_duels.unavailable',
        'The friend duel rooms are unavailable',
      ),
    );
  }

  final stopped = await ownerSwitchStop(root, OwnerSwitch.friendDuels);
  if (stopped != null) {
    return stopped;
  }

  final group = GroupId.tryParse(id);
  if (group is Err<GroupId>) {
    return errorResponse(group.error);
  }

  final principal = context.read<AuthenticatedUser>();
  final removed = await removeMember(
    principal: principal,
    duelId: duelId,
    teamId: teamId,
    userId: userId,
  );
  if (removed is Err<FriendDuel>) {
    return errorResponse(removed.error);
  }

  return Response.json(body: const <String, Object?>{'removed': true});
}
