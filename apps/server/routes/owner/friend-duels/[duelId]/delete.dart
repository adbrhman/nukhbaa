import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

// NKfdl21b
/// `POST /owner/friend-duels/{duelId}/delete` -- the owner deletes a room
/// (docs/handoff/friends-duels-plan.md, fdl21b; `ModerateFriendDuel`). There is
/// no body: the actor is the verified principal.
///
/// The room is hidden, in any state, suspended or not; its rows stay and
/// nothing in it changes after. An already deleted room is refused
/// (`friend_duel.deleted`). It is a `POST`, not a `DELETE`: the file name is
/// an action on the room, not the removal of a resource.
///
/// It answers `{"deleted": true}`: the owner's list is read again for the
/// room's new state. Anyone but an owner seat gets the owner gate's `404`
/// (`/owner` middleware); the use-case checks the seat again
/// (`admin.owner_only`). The owners' `friend_duels` switch does not stop this
/// route (plan, section 29). `405` on any other method.
Future<Response> onRequest(RequestContext context, String duelId) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final moderate = root.moderateFriendDuel;
  if (moderate == null) {
    return errorResponse(
      const AppError.transient(
        'friend_duels.unavailable',
        'The friend duel rooms are unavailable',
      ),
    );
  }

  final principal = context.read<AuthenticatedUser>();
  final moderated = await moderate(
    principal: principal,
    duelId: duelId,
    action: FriendDuelModeration.delete,
  );
  if (moderated is Err<FriendDuel>) {
    return errorResponse(moderated.error);
  }
  return Response.json(body: const <String, Object?>{'deleted': true});
}
