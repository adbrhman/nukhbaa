import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/friend_duel_dto_mapper.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKfdl18
/// `POST /groups/{id}/duels/{duelId}/join` -- a member of the group takes a
/// seat in a room that is still gathering (docs/handoff/friends-duels-plan.md,
/// fdl18; `JoinFriendDuel`). There is no body: the player is the verified
/// principal.
///
/// It answers the room's page as `GET /groups/{id}/duels/{duelId}` does (a
/// `FriendDuelSheetDto`), read after the seat, so the app shows the room at
/// once with its new member count and status.
///
/// The seat is taken before that read. If the read fails the failure is
/// answered as it is, and the seat stays: a retry meets
/// `friend_duel.already_member` (`409`) and `GET` shows the room. The use-case
/// decides who may join by the room's own group, so the `{id}` of the path is
/// only checked for its shape here.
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
  final joinRoom = root.joinFriendDuel;
  final getRoom = root.getFriendDuel;
  if (joinRoom == null || getRoom == null) {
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
  final joined = await joinRoom(principal: principal, duelId: duelId);
  if (joined is Err<FriendDuel>) {
    return errorResponse(joined.error);
  }

  final read = await getRoom(principal: principal, duelId: duelId);
  if (read is Err<FriendDuelReading>) {
    return errorResponse(read.error);
  }
  final reading = (read as Ok<FriendDuelReading>).value;

  return Response.json(body: friendDuelSheetToDto(reading).toJson());
}
