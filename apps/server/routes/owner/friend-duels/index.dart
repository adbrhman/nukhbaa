import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/friend_duel_dto_mapper.dart';
import 'package:shared/shared.dart';

// NKfdl20b
/// `GET /owner/friend-duels` -- the owner reads every friend duel room of
/// every group, newest first, deleted and suspended rooms included, as an
/// [OwnerFriendDuelListDto] (docs/handoff/friends-duels-plan.md, fdl20b;
/// `ListAllFriendDuels`).
///
/// Anyone but an owner seat gets the owner gate's `404` (`/owner` middleware);
/// the use-case checks the seat again (`admin.owner_only`). The owners'
/// `friend_duels` switch does not stop this route: the owner keeps seeing the
/// rooms while players are paused (plan, section 29). `405` on any other
/// method.
///
/// One read names every creator and champion of the list. A failed name read
/// is answered as it failed: the list is read-only, so the owner retries.
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final listRooms = root.listAllFriendDuels;
  final profiles = root.friendDuelProfiles;
  if (listRooms == null || profiles == null) {
    return errorResponse(
      const AppError.transient(
        'friend_duels.unavailable',
        'The friend duel rooms are unavailable',
      ),
    );
  }

  final principal = context.read<AuthenticatedUser>();
  final listed = await listRooms(principal: principal);
  if (listed is Err<List<FriendDuelOverview>>) {
    return errorResponse(listed.error);
  }
  final rooms = (listed as Ok<List<FriendDuelOverview>>).value;

  final named = <UserId>{
    for (final room in rooms) ...[room.duel.creatorId, ?room.championId],
  };
  var names = const <UserId, WeeklyLeagueMemberProfile>{};
  if (named.isNotEmpty) {
    final read = await profiles.profilesOf(named.toList());
    if (read is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return errorResponse(read.error);
    }
    names = (read as Ok<Map<UserId, WeeklyLeagueMemberProfile>>).value;
  }

  return Response.json(
    body: OwnerFriendDuelListDto(
      duels: [for (final room in rooms) ownerFriendDuelToDto(room, names)],
    ).toJson(),
  );
}
