import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKfdl19
/// `POST /groups/{id}/duels/{duelId}/cancel` -- the creator cancels their
/// room before the owner approves it (docs/handoff/friends-duels-plan.md,
/// fdl19; `CancelFriendDuel`). There is no body: the caller is the verified
/// principal.
///
/// It answers `{"cancelled": true}`: the app leaves the room's page, and a
/// cancelled room is hidden from the lists. Another member of the group is
/// refused (`401` `friend_duel.not_creator`); a room the caller cannot see is
/// `friend_duel.not_found`. A cancelled room no longer counts as its
/// creator's open room, so they may open another.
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
  final cancelRoom = root.cancelFriendDuel;
  if (cancelRoom == null) {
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
  final cancelled = await cancelRoom(principal: principal, duelId: duelId);
  if (cancelled is Err<FriendDuel>) {
    return errorResponse(cancelled.error);
  }
  return Response.json(body: const <String, Object?>{'cancelled': true});
}
