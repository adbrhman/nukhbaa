import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/json_body.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKtmd09c2
/// `POST /groups/{id}/duels/{duelId}/teams` -- a member of the group opens
/// and names their own team in a team room that is still gathering, and
/// leads it (docs/handoff/friends-duels-plan.md, tmd09c2;
/// `OpenFriendDuelTeam`). The body is `{ "name": string }`; the leader is the
/// verified principal, never a body field.
///
/// It answers the team as stored, a [FriendDuelTeamDto]
/// (`{id, name, leader_id}`), and not the room's page: the app needs the new
/// team's id to add players to it, and the page does not carry the teams
/// until tmd09d. The room's page is read with
/// `GET /groups/{id}/duels/{duelId}`. The use-case decides who may open a
/// team by the room's own group, so the `{id}` of the path is only checked
/// for its shape here (as in `join`).
///
/// While the owners' `friend_duels` switch is off it is refused (`409`
/// `friend_duels.paused`).
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final openTeam = root.openFriendDuelTeam;
  if (openTeam == null) {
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
  final name = requireString(
    (bodyResult as Ok<Map<String, Object?>>).value,
    'name',
  );
  if (name is Err<String>) {
    return errorResponse(name.error);
  }

  final principal = context.read<AuthenticatedUser>();
  final opened = await openTeam(
    principal: principal,
    duelId: duelId,
    name: (name as Ok<String>).value,
  );
  if (opened is Err<FriendDuelTeam>) {
    return errorResponse(opened.error);
  }
  final team = (opened as Ok<FriendDuelTeam>).value;

  return Response.json(
    body: FriendDuelTeamDto(
      id: team.id.value,
      name: team.name,
      leaderId: team.leaderId.value,
    ).toJson(),
  );
}
