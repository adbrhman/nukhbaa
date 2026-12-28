import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/json_body.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKtlg10e4
/// `POST /groups/{id}/duels/{duelId}/start` -- the organizer of a full team
/// room starts the competition, which sends the room to the owner's review
/// (docs/handoff/two-leg-duels-plan.md, tlg10e; `StartFriendDuelTeamRoom`).
/// The body is `{ "confirmed"?: bool }`: true accepts unbalanced teams.
///
/// It answers `{"started": true}`; the room is read with its page. The
/// use-case decides by the room's own group, so the `{id}` of the path is
/// only checked for its shape here (as in `leave`).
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
  final start = root.startFriendDuelTeamRoom;
  if (start == null) {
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

  final body = await readJsonObject(context.request);
  if (body is Err<Map<String, Object?>>) {
    return errorResponse(body.error);
  }
  final confirmed = (body as Ok<Map<String, Object?>>).value['confirmed'];
  if (confirmed != null && confirmed is! bool) {
    return errorResponse(
      const AppError.validation(
        'request.field_type',
        'Field "confirmed" must be a boolean when present',
      ),
    );
  }

  final principal = context.read<AuthenticatedUser>();
  final started = await start(
    principal: principal,
    duelId: duelId,
    confirmed: confirmed == true,
  );
  if (started is Err<FriendDuel>) {
    return errorResponse(started.error);
  }

  return Response.json(body: const <String, Object?>{'started': true});
}
