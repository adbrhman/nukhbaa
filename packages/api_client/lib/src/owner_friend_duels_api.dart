import 'package:api_client/src/api_transport.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';

// NKfdl23
/// Typed client for the owner's side of the friend duel rooms
/// (docs/handoff/friends-duels-plan.md, fdl23): the routes under
/// `/owner/friend-duels`. The players' routes are in `FriendDuelsApi`.
///
/// Who is the owner and what a room allows are decided by the server; this
/// client only carries the answer. Every action answers `true` and the app
/// reads the list again for the room's new state. Every method returns a
/// typed [Result] and never throws.
final class OwnerFriendDuelsApi {
  /// Creates the owner's friend duels client over the shared [ApiTransport].
  const OwnerFriendDuelsApi(this._transport);

  final ApiTransport _transport;

  /// `GET /owner/friend-duels` -- every group's rooms, newest first, deleted
  /// and suspended ones included.
  Future<Result<OwnerFriendDuelListDto>> list() {
    return _transport.getObject<OwnerFriendDuelListDto>(
      '/owner/friend-duels',
      parse: OwnerFriendDuelListDto.fromJson,
    );
  }

  /// `POST .../{duelId}/approve` -- draws the seats and starts the room.
  Future<Result<bool>> approve(String duelId) =>
      _act(duelId, 'approve', 'approved');

  /// `POST .../{duelId}/reject` -- refuses a room waiting for approval.
  Future<Result<bool>> reject(String duelId) =>
      _act(duelId, 'reject', 'rejected');

  /// `POST .../{duelId}/suspend` -- holds an open room.
  Future<Result<bool>> suspend(String duelId) =>
      _act(duelId, 'suspend', 'suspended');

  /// `POST .../{duelId}/resume` -- releases a suspended room.
  Future<Result<bool>> resume(String duelId) =>
      _act(duelId, 'resume', 'resumed');

  /// `POST .../{duelId}/delete` -- hides the room for good.
  Future<Result<bool>> delete(String duelId) =>
      _act(duelId, 'delete', 'deleted');

  Future<Result<bool>> _act(String duelId, String verb, String flag) {
    return _transport.postObject<bool>(
      '/owner/friend-duels/${Uri.encodeComponent(duelId)}/$verb',
      body: const <String, Object?>{},
      parse: (json) => json[flag] == true,
    );
  }
}
