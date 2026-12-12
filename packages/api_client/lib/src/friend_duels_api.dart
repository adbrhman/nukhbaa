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

  /// `POST /groups/{groupId}/duels` -- opens a room of [size] seats named
  /// [name]; the caller sits in it.
  Future<Result<FriendDuelDto>> create(
    String groupId, {
    required String name,
    required int size,
  }) {
    return _transport.postObject<FriendDuelDto>(
      _rooms(groupId),
      body: CreateFriendDuelRequestDto(name: name, size: size).toJson(),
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

  static String _rooms(String groupId) =>
      '/groups/${Uri.encodeComponent(groupId)}/duels';

  static String _room(String groupId, String duelId) =>
      '${_rooms(groupId)}/${Uri.encodeComponent(duelId)}';
}
