import 'package:api_client/src/api_transport.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

// NKfdl22
/// Typed client for the players' side of the friend duel rooms
/// (docs/handoff/friends-duels-plan.md, fdl22): the routes under
/// `/groups/{groupId}/duels`. The owners' routes are not here (fdl23).
///
/// Membership, the room's rules and the `friend_duels` switch are all decided
/// by the server; this client only carries the answer. Every method returns a
/// typed [Result] and never throws.
final class FriendDuelsApi {
  /// Creates the friend duels client over the shared [ApiTransport].
  const FriendDuelsApi(this._transport);

  final ApiTransport _transport;

  /// `GET /groups/{groupId}/duels` -- the group's rooms, newest first.
  Future<Result<FriendDuelListDto>> list(String groupId) {
    return _transport.getObject<FriendDuelListDto>(
      _rooms(groupId),
      parse: FriendDuelListDto.fromJson,
    );
  }

  // NKtmd10 create
  /// `POST /groups/{groupId}/duels` -- opens a room of [size] seats named
  /// [name]; the caller sits in it. A team room ([mode] is
  /// [FriendDuelDto.modeTeams]) also sends [teamSize], the players per team,
  /// and [size] is then the teams times [teamSize]. The server checks both.
  Future<Result<FriendDuelDto>> create(
    String groupId, {
    required String name,
    required int size,
    String mode = FriendDuelDto.modeIndividual,
    int? teamSize,
  }) {
    return _transport.postObject<FriendDuelDto>(
      _rooms(groupId),
      body: CreateFriendDuelRequestDto(
        name: name,
        size: size,
        mode: mode,
        teamSize: teamSize,
      ).toJson(),
      parse: FriendDuelDto.fromJson,
    );
  }

  /// `GET /groups/{groupId}/duels/{duelId}` -- the room's page.
  Future<Result<FriendDuelSheetDto>> sheet(String groupId, String duelId) {
    return _transport.getObject<FriendDuelSheetDto>(
      _room(groupId, duelId),
      parse: FriendDuelSheetDto.fromJson,
    );
  }

  /// `POST /groups/{groupId}/duels/{duelId}/join` -- takes a seat and
  /// answers the room's page.
  Future<Result<FriendDuelSheetDto>> join(String groupId, String duelId) {
    return _transport.postObject<FriendDuelSheetDto>(
      '${_room(groupId, duelId)}/join',
      body: const <String, Object?>{},
      parse: FriendDuelSheetDto.fromJson,
    );
  }

  /// `POST /groups/{groupId}/duels/{duelId}/leave` -- gives up the caller's
  /// seat before the owner approves the room.
  Future<Result<bool>> leave(String groupId, String duelId) {
    return _transport.postObject<bool>(
      '${_room(groupId, duelId)}/leave',
      body: const <String, Object?>{},
      parse: (json) => json['left'] == true,
    );
  }

  /// `POST /groups/{groupId}/duels/{duelId}/cancel` -- the creator cancels
  /// the room before the owner approves it.
  Future<Result<bool>> cancel(String groupId, String duelId) {
    return _transport.postObject<bool>(
      '${_room(groupId, duelId)}/cancel',
      body: const <String, Object?>{},
      parse: (json) => json['cancelled'] == true,
    );
  }

  // NKfdl26b4
  /// `GET /groups/{groupId}/duels/{duelId}/rounds/{number}` -- one round of
  /// the room, fixture by fixture, as the caller plays it.
  ///
  /// The server decides what the caller may read: only a player of the room
  /// reads its rounds, only the finalists read the final, and the opponent's
  /// pick of a fixture arrives once that fixture has kicked off. A [number]
  /// outside the room's rounds is refused by the server
  /// (`friend_duel.round_invalid`); this client does not second-guess it.
  Future<Result<FriendDuelRoundDto>> round(
    String groupId,
    String duelId,
    int number,
  ) {
    return _transport.getObject<FriendDuelRoundDto>(
      '${_room(groupId, duelId)}/rounds/$number',
      parse: FriendDuelRoundDto.fromJson,
    );
  }

  // NKtlg08
  /// `GET /groups/{groupId}/duels/{duelId}/ties` -- the two-leg knockout of a
  /// **team** room: every tie by stage then place, with its legs and totals.
  ///
  /// Who may read it is what [sheet] asks. Teams come by id (the room's page
  /// names them), and every total is the server's; nothing is summed here. A
  /// room with no draw yet answers with no tie.
  Future<Result<FriendDuelTiesDto>> ties(String groupId, String duelId) {
    return _transport.getObject<FriendDuelTiesDto>(
      '${_room(groupId, duelId)}/ties',
      parse: FriendDuelTiesDto.fromJson,
    );
  }

  // NKtlg10f
  /// `GET /groups/{groupId}/duels/{duelId}/balance` -- how even the teams of
  /// a **team** room are, or null when there is nothing to compare.
  Future<Result<FriendDuelBalanceDto?>> balance(String groupId, String duelId) {
    return _transport.getObject<FriendDuelBalanceDto?>(
      '${_room(groupId, duelId)}/balance',
      parse: (json) => switch (json['balance']) {
        final Map<String, Object?> balance => FriendDuelBalanceDto.fromJson(
          balance,
        ),
        null when json.containsKey('balance') => null,
        _ => throw const FormatException('balance'),
      },
    );
  }

  /// `PUT /groups/{groupId}/duels/{duelId}/teams/{teamId}/members/{userId}`
  /// -- the organizer moves [userId] to the team [teamId]; into a full team,
  /// [swapWith] is its player who goes the other way. The answer is
  /// `{"moved": true}` and not the room's page: read it again with [sheet].
  Future<Result<bool>> moveTeamMember(
    String groupId,
    String duelId,
    String teamId,
    String userId, {
    String? swapWith,
  }) {
    return _transport.putObject<bool>(
      '${_teamMembers(groupId, duelId, teamId)}/${Uri.encodeComponent(userId)}',
      body: <String, Object?>{'swap_with': ?swapWith},
      parse: (json) => json['moved'] == true,
    );
  }

  /// `POST /groups/{groupId}/duels/{duelId}/distribute` -- the organizer has
  /// the players distributed by their points of the month.
  Future<Result<bool>> distribute(String groupId, String duelId) {
    return _transport.postObject<bool>(
      '${_room(groupId, duelId)}/distribute',
      body: const <String, Object?>{},
      parse: (json) => json['distributed'] == true,
    );
  }

  /// `POST /groups/{groupId}/duels/{duelId}/start` -- the organizer starts a
  /// full team room, which sends it to the owner's review. An unbalanced room
  /// is refused (`friend_duel.unbalanced_not_confirmed`) unless [confirmed].
  Future<Result<bool>> start(
    String groupId,
    String duelId, {
    bool confirmed = false,
  }) {
    return _transport.postObject<bool>(
      '${_room(groupId, duelId)}/start',
      body: <String, Object?>{'confirmed': confirmed},
      parse: (json) => json['started'] == true,
    );
  }

  // NKtmd10 teams
  /// `GET /groups/{groupId}/duels/{duelId}/rounds/{number}` of a **team**
  /// room: one round, fixture by fixture, as the caller plays it. It is the
  /// route [round] reads; the round does not say which mode it is of, so the
  /// caller takes the room's mode from its page ([FriendDuelDto.mode]) and
  /// calls this one for [FriendDuelDto.modeTeams].
  ///
  /// Teams and players come by id (the room's page names them). The picks of
  /// the caller's teammates and of the opposing team's players arrive once a
  /// fixture has kicked off, never before, and a secret opposing team carries
  /// no id. A [number] outside the room's rounds is refused by the server.
  Future<Result<FriendDuelTeamRoundDto>> teamRound(
    String groupId,
    String duelId,
    int number,
  ) {
    return _transport.getObject<FriendDuelTeamRoundDto>(
      '${_room(groupId, duelId)}/rounds/$number',
      parse: FriendDuelTeamRoundDto.fromJson,
    );
  }

  /// `POST /groups/{groupId}/duels/{duelId}/teams` -- the caller opens a team
  /// named [name] and leads it. The server decides who may (one team per
  /// leader, the room's team count, the organizer's reserved team) and
  /// answers the new team, whose id [addTeamMember] needs.
  Future<Result<FriendDuelTeamDto>> openTeam(
    String groupId,
    String duelId, {
    required String name,
  }) {
    return _transport.postObject<FriendDuelTeamDto>(
      _teams(groupId, duelId),
      body: <String, Object?>{'name': name},
      parse: FriendDuelTeamDto.fromJson,
    );
  }

  /// `POST /groups/{groupId}/duels/{duelId}/teams/{teamId}/members` -- the
  /// team's leader seats [userId], a member of the room's group, in the team.
  /// The answer is `{"added": true}` and not the room's page: read the page
  /// again with [sheet].
  Future<Result<bool>> addTeamMember(
    String groupId,
    String duelId,
    String teamId, {
    required String userId,
  }) {
    return _transport.postObject<bool>(
      _teamMembers(groupId, duelId, teamId),
      body: <String, Object?>{'user_id': userId},
      parse: (json) => json['added'] == true,
    );
  }

  /// `DELETE /groups/{groupId}/duels/{duelId}/teams/{teamId}/members/{userId}`
  /// -- the team's leader removes [userId] from the team, or a player removes
  /// himself. The answer is `{"removed": true}` and not the room's page: the
  /// one who left may no longer read it.
  Future<Result<bool>> removeTeamMember(
    String groupId,
    String duelId,
    String teamId,
    String userId,
  ) {
    return _transport.deleteObject<bool>(
      '${_teamMembers(groupId, duelId, teamId)}/${Uri.encodeComponent(userId)}',
      parse: (json) => json['removed'] == true,
    );
  }

  static String _teams(String groupId, String duelId) =>
      '${_room(groupId, duelId)}/teams';

  static String _teamMembers(String groupId, String duelId, String teamId) =>
      '${_teams(groupId, duelId)}/${Uri.encodeComponent(teamId)}/members';

  static String _rooms(String groupId) =>
      '/groups/${Uri.encodeComponent(groupId)}/duels';

  static String _room(String groupId, String duelId) =>
      '${_rooms(groupId)}/${Uri.encodeComponent(duelId)}';
}
