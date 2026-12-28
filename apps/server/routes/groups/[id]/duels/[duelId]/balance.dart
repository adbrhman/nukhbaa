import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/friend_duel_dto_mapper.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';

// NKtlg10e1
/// `GET /groups/{id}/duels/{duelId}/balance` -- how even the teams of a room
/// are (docs/handoff/two-leg-duels-plan.md, tlg10e), as
/// `{"balance": FriendDuelBalanceDto | null}` (`GetFriendDuelBalance`). Null
/// means there is nothing to compare.
///
/// The use-case decides who reads it by the room's own group; the `{id}` of
/// the path is only checked for its shape here (as in `leave`).
///
/// While the owners' `friend_duels` switch is off it is refused (`409`
/// `friend_duels.paused`).
Future<Response> onRequest(
  RequestContext context,
  String id,
  String duelId,
) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final getBalance = root.getFriendDuelBalance;
  if (getBalance == null) {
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
  final read = await getBalance(principal: principal, duelId: duelId);
  if (read is Err<FriendDuelBalance?>) {
    return errorResponse(read.error);
  }
  final balance = (read as Ok<FriendDuelBalance?>).value;

  return Response.json(
    body: <String, Object?>{
      'balance': balance == null
          ? null
          : friendDuelBalanceToDto(balance).toJson(),
    },
  );
}
