import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

// NKfdl21b
/// `POST /owner/friend-duels/{duelId}/resume` -- the owner resumes a suspended room
/// (docs/handoff/friends-duels-plan.md, fdl21b; `ModerateFriendDuel`). There is
/// no body: the actor is the verified principal.
///
/// The room leaves its suspension and moves again from the next round; a room
/// that is not suspended is refused (`friend_duel.not_suspended`) and so is a
/// deleted one (`friend_duel.deleted`).
///
/// It answers `{"resumed": true}`: the owner's list is read again for the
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
    action: FriendDuelModeration.resume,
  );
  if (moderated is Err<FriendDuel>) {
    return errorResponse(moderated.error);
  }
  return Response.json(body: const <String, Object?>{'resumed': true});
}
