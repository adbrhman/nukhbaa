import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

// NKfdl21a
/// `POST /owner/friend-duels/{duelId}/suspend` -- the owner suspends an
/// unfinished room (docs/handoff/friends-duels-plan.md, fdl21a;
/// `ModerateFriendDuel`). There is no body: the actor is the verified
/// principal.
///
/// The room keeps its status and nothing in it moves until the owner resumes
/// it (fdl21b); a finished, cancelled, rejected, already suspended or deleted
/// room is refused. No reason is kept.
///
/// It answers `{"suspended": true}`: the owner's list is read again for the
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
    action: FriendDuelModeration.suspend,
  );
  if (moderated is Err<FriendDuel>) {
    return errorResponse(moderated.error);
  }
  return Response.json(body: const <String, Object?>{'suspended': true});
}
