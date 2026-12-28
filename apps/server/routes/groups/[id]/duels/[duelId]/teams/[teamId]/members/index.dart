import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/json_body.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKtmd09c3
/// `POST /groups/{id}/duels/{duelId}/teams/{teamId}/members` -- the leader
/// of a team adds a member of the group to it, with no acceptance asked
/// (docs/handoff/friends-duels-plan.md, tmd09c3; `AddFriendDuelTeamMember`).
/// The body is `{ "user_id": string }`; the leader is the verified
/// principal, never a body field.
///
/// It answers `{"added": true}` and not the room's page (plan section 75):
/// the page does not carry the teams until tmd09d, and a page read after the
/// seat could fail on a seat that is taken. The room's page, with its new
/// status when this seat filled it, is read with
/// `GET /groups/{id}/duels/{duelId}`. The use-case decides who may add by the
/// room's own group and by the team's leader, so the `{id}` of the path is
/// only checked for its shape here (as in `join`).
///
/// While the owners' `friend_duels` switch is off it is refused (`409`
/// `friend_duels.paused`).
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
  String teamId,
) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final addMember = root.addFriendDuelTeamMember;
  if (addMember == null) {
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

  final bodyResult = await readJsonObject(context.request);
  if (bodyResult is Err<Map<String, Object?>>) {
    return errorResponse(bodyResult.error);
  }
  final userId = requireString(
    (bodyResult as Ok<Map<String, Object?>>).value,
    'user_id',
  );
  if (userId is Err<String>) {
    return errorResponse(userId.error);
  }

  final principal = context.read<AuthenticatedUser>();
  final added = await addMember(
    principal: principal,
    duelId: duelId,
    teamId: teamId,
    userId: (userId as Ok<String>).value,
  );
  if (added is Err<FriendDuel>) {
    return errorResponse(added.error);
  }

  return Response.json(body: const <String, Object?>{'added': true});
}
