import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKtlg10e3
/// `POST /groups/{id}/duels/{duelId}/distribute` -- the organizer of a team
/// room has its players distributed by their points of the month
/// (docs/handoff/two-leg-duels-plan.md, tlg10e;
/// `DistributeFriendDuelTeams`). There is no body.
///
/// It answers `{"distributed": true}`; the teams are read with the room's
/// page. The use-case decides by the room's own group, so the `{id}` of the
/// path is only checked for its shape here (as in `leave`).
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
  final distribute = root.distributeFriendDuelTeams;
  if (distribute == null) {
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
  final done = await distribute(principal: principal, duelId: duelId);
  if (done is Err<FriendDuel>) {
    return errorResponse(done.error);
  }

  return Response.json(body: const <String, Object?>{'distributed': true});
}
