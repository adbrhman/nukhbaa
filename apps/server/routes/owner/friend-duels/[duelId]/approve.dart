import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:shared/shared.dart';

// NKfdl20c
/// `POST /owner/friend-duels/{duelId}/approve` -- the owner approves a full
/// room (docs/handoff/friends-duels-plan.md, fdl20c; `ReviewFriendDuel`).
/// There is no body: the reviewer is the verified principal.
///
/// The room must be waiting for the owner, full, not suspended and not
/// deleted; the seats and the round order are drawn and the room starts. A
/// room that changed players between the read and the write is refused (`409`
/// `friend_duel.players_changed`) and the owner approves again.
///
/// It answers `{"approved": true}`: the owner's list is read again for the
/// room's new state. Anyone but an owner seat gets the owner gate's `404`
/// (`/owner` middleware); the use-case checks the seat again
/// (`admin.owner_only`). The owners' `friend_duels` switch does not stop this
/// route (plan, section 29). `405` on any other method.
Future<Response> onRequest(RequestContext context, String duelId) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final review = root.reviewFriendDuel;
  if (review == null) {
    return errorResponse(
      const AppError.transient(
        'friend_duels.unavailable',
        'The friend duel rooms are unavailable',
      ),
    );
  }

  final principal = context.read<AuthenticatedUser>();
  final reviewed = await review(
    principal: principal,
    duelId: duelId,
    decision: FriendDuelReviewDecision.approve,
  );
  if (reviewed is Err<FriendDuel>) {
    return errorResponse(reviewed.error);
  }
  return Response.json(body: const <String, Object?>{'approved': true});
}
