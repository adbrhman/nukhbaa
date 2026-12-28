import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/friend_duel_dto_mapper.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKtlg07b
/// `GET /groups/{id}/duels/{duelId}/ties` -- the two-leg knockout of a team
/// room (docs/handoff/two-leg-duels-plan.md, tlg07b), as a `FriendDuelTiesDto`
/// (`GetFriendDuelTies`).
///
/// Who reads it, and what a wrong path is told, are the room page's rules. It
/// stops with the owners' `friend_duels` switch, as that page does.
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final getTies = root.getFriendDuelTies;
  if (getTies == null) {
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
  final read = await getTies(principal: principal, duelId: duelId);
  if (read is Err<FriendDuelTiesReading>) {
    return errorResponse(read.error);
  }
  final reading = (read as Ok<FriendDuelTiesReading>).value;

  if (reading.duel.groupId.value.toLowerCase() != id.toLowerCase()) {
    return errorResponse(
      const AppError.invariant(
        'friend_duel.not_found',
        'There is no such room',
      ),
    );
  }

  return Response.json(body: friendDuelTiesToDto(reading).toJson());
}
