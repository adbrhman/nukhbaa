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
/// `GET /groups/{id}/duels/{duelId}` -- the page of one friend duel room
/// (docs/handoff/friends-duels-plan.md, fdl18), as a `FriendDuelSheetDto`
/// (`GetFriendDuel`).
///
/// The players of the room see its rounds; every member of the group sees
/// its table (the use-case's rule). A room that is missing, deleted, not the
/// reader's to see, or that belongs to another group than the one in the
/// path is `friend_duel.not_found` for all four, so a wrong path teaches
/// nothing about a room.
///
/// While the owners' `friend_duels` switch is off the read is refused (`409`
/// `friend_duels.paused`), as the list is. The `/groups` subtree is already
/// behind `bearerAuth` (`routes/groups/_middleware.dart`).
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final getRoom = root.getFriendDuel;
  if (getRoom == null) {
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

  final principal = context.read<AuthenticatedUser>();
  final read = await getRoom(principal: principal, duelId: duelId);
  if (read is Err<FriendDuelReading>) {
    return errorResponse(read.error);
  }
  final reading = (read as Ok<FriendDuelReading>).value;

  if (reading.duel.groupId.value.toLowerCase() != id.toLowerCase()) {
    return errorResponse(
      const AppError.invariant(
        'friend_duel.not_found',
        'There is no such room',
      ),
    );
  }

  return Response.json(body: friendDuelSheetToDto(reading).toJson());
}
