import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/error_envelope.dart';
import 'package:server/http/friend_duel_dto_mapper.dart';
import 'package:server/http/json_body.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:server/http/rate_limit.dart';
import 'package:shared/shared.dart';

// NKfdl17c
/// The friend duel rooms of the group [id]
/// (docs/handoff/friends-duels-plan.md, fdl17c).
///
/// * `GET /groups/{id}/duels` -- a member of the group reads its rooms,
///   newest first, as a [FriendDuelListDto] (`ListFriendDuels`).
/// * `POST /groups/{id}/duels` -- a member opens a room with the body
///   `{ "name": string, "size": int, "mode"?: string, "team_size"?: int }`
///   and reads it back as a [FriendDuelDto] (`CreateFriendDuel`). `mode` is
///   `individual` (the default, also when null) or `teams`; a team room
///   names its `team_size` and its `size` counts players (teams times team
///   size). tmd09b: a team room answers `member_count` 0 and `is_member`
///   false, since its organizer sits when he opens his team. The creator is
///   the verified principal, never a body field. At most 10 attempts an
///   hour per player.
///
/// While the owners' `friend_duels` switch is off both are refused (`409`
/// `friend_duels.paused`). The route makes no authz decision: membership and
/// the room's rules live in the use-cases and the database. The `/groups`
/// subtree is already behind `bearerAuth` (`routes/groups/_middleware.dart`).
Future<Response> onRequest(RequestContext context, String id) async {
  final method = context.request.method;
  if (method != HttpMethod.get && method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final root = await context.read<Future<CompositionRoot>>();
  final listRooms = root.listFriendDuels;
  final createRoom = root.createFriendDuel;
  final profiles = root.friendDuelProfiles;
  if (listRooms == null || createRoom == null || profiles == null) {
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
  return method == HttpMethod.get
      ? _list(listRooms, profiles, principal, id)
      : _create(context, createRoom, profiles, principal, id);
}

Future<Response> _list(
  ListFriendDuels listRooms,
  WeeklyLeagueProfileReader profiles,
  AuthenticatedUser principal,
  String groupId,
) async {
  final listed = await listRooms(principal: principal, groupId: groupId);
  if (listed is Err<List<FriendDuelListing>>) {
    return errorResponse(listed.error);
  }
  final rooms = (listed as Ok<List<FriendDuelListing>>).value;

  // One read names every creator and champion of the list.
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
    body: FriendDuelListDto(
      duels: [for (final room in rooms) friendDuelListingToDto(room, names)],
    ).toJson(),
  );
}

Future<Response> _create(
  RequestContext context,
  CreateFriendDuel createRoom,
  WeeklyLeagueProfileReader profiles,
  AuthenticatedUser principal,
  String groupId,
) async {
  final limited = limitPlayerAppend(PlayerAppend.friendDuelCreate, principal);
  if (limited != null) {
    return limited;
  }

  final group = GroupId.tryParse(groupId);
  if (group is Err<GroupId>) {
    return errorResponse(group.error);
  }

  final bodyResult = await readJsonObject(context.request);
  if (bodyResult is Err<Map<String, Object?>>) {
    return errorResponse(bodyResult.error);
  }
  final body = (bodyResult as Ok<Map<String, Object?>>).value;

  final name = requireString(body, 'name');
  if (name is Err<String>) {
    return errorResponse(name.error);
  }
  final size = requireInt(body, 'size');
  if (size is Err<int>) {
    return errorResponse(size.error);
  }

  // NKtmd09b: an absent or null mode is an individual room.
  final modeField = optionalString(body, 'mode');
  if (modeField is Err<String?>) {
    return errorResponse(modeField.error);
  }
  var mode = FriendDuelMode.individual;
  final modeToken = (modeField as Ok<String?>).value;
  if (modeToken != null) {
    final parsed = FriendDuelMode.tryParse(modeToken);
    if (parsed is Err<FriendDuelMode>) {
      return errorResponse(parsed.error);
    }
    mode = (parsed as Ok<FriendDuelMode>).value;
  }
  final teamSize = _optionalInt(body, 'team_size');
  if (teamSize is Err<int?>) {
    return errorResponse(teamSize.error);
  }

  final created = await createRoom(
    principal: principal,
    groupId: (group as Ok<GroupId>).value,
    name: (name as Ok<String>).value,
    size: (size as Ok<int>).value,
    mode: mode,
    teamSize: (teamSize as Ok<int?>).value,
  );
  if (created is Err<FriendDuel>) {
    return errorResponse(created.error);
  }
  final duel = (created as Ok<FriendDuel>).value;

  // The room is stored by now: a failed name read must not answer as a
  // failed create, or the retry would meet "you already have an open room".
  // The mapper sends a name it was not given as empty.
  final read = await profiles.profilesOf([duel.creatorId]);
  final names = switch (read) {
    Ok<Map<UserId, WeeklyLeagueMemberProfile>>(:final value) => value,
    Err<Map<UserId, WeeklyLeagueMemberProfile>>() =>
      const <UserId, WeeklyLeagueMemberProfile>{},
  };

  // A team room seats nobody yet: its organizer sits when he opens his team.
  final seated = duel.mode == FriendDuelMode.individual;
  return Response.json(
    body: friendDuelToDto(
      duel,
      memberCount: seated ? 1 : 0,
      isMember: seated,
      profiles: names,
    ).toJson(),
  );
}

/// An optional integer field of [body]: null when absent or null, a
/// `400 request.field_type` when it is anything but an integer (a string
/// would otherwise read as no team size and fail later with another code).
Result<int?> _optionalInt(Map<String, Object?> body, String field) {
  final value = body[field];
  if (value == null || value is int) {
    return Result.ok(value as int?);
  }
  return Result.err(
    AppError.validation(
      'request.field_type',
      'Field "$field" must be an integer when present',
    ),
  );
}
