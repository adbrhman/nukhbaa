import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// In-memory [FriendDuelStore]: keeps the rooms and their players, and
/// applies the rules the database and the adapter enforce (one unfinished
/// room per creator; a seat only in a gathering room, once, below the size;
/// a departure only before the owner approves).
final class InMemoryFriendDuelStore implements FriendDuelStore {
  /// The rooms, in the order they were stored.
  final List<FriendDuel> rooms = <FriendDuel>[];

  /// The players of each room (by room id), in the order they joined.
  final Map<String, List<String>> players = <String, List<String>>{};

  /// What was done, as `action:roomId:userId`, in order.
  final List<String> actions = <String>[];

  /// The `at` of the last seat or departure.
  DateTime? lastAt;

  /// Fails every write with this error while set.
  AppError? failWith;

  /// Fails every read with this error while set.
  AppError? failFindWith;

  int _indexOf(FriendDuelId id) =>
      rooms.indexWhere((room) => room.id.value == id.value);

  @override
  Future<Result<void>> createWithCreator(FriendDuel duel) async {
    final failure = failWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final hasOpenRoom = rooms.any(
      (room) =>
          room.creatorId.value == duel.creatorId.value &&
          room.status.isOpen &&
          !room.isDeleted,
    );
    if (hasOpenRoom) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.creator_has_open_room',
          'The creator already has an unfinished room',
        ),
      );
    }
    rooms.add(duel);
    players[duel.id.value] = <String>[duel.creatorId.value];
    actions.add('created:${duel.id.value}:${duel.creatorId.value}');
    return const Result.ok(null);
  }

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async {
    final failure = failFindWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final index = _indexOf(id);
    return Result.ok(index < 0 ? null : rooms[index]);
  }

  @override
  Future<Result<FriendDuel>> addPlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) async {
    final failure = failWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final index = _indexOf(duelId);
    if (index < 0 || rooms[index].isDeleted) {
      return const Result.err(
        AppError.invariant('friend_duel.not_found', 'There is no such room'),
      );
    }
    var room = rooms[index];
    if (room.isSuspended) {
      return const Result.err(
        AppError.invariant('friend_duel.suspended', 'The room is suspended'),
      );
    }
    if (room.status != FriendDuelStatus.gathering) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_gathering',
          'The room is not gathering players',
        ),
      );
    }
    final seated = players.putIfAbsent(duelId.value, () => <String>[]);
    if (seated.contains(userId.value)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.already_member',
          'The player is already in the room',
        ),
      );
    }
    if (seated.length >= room.size) {
      return const Result.err(
        AppError.invariant('friend_duel.room_full', 'The room is full'),
      );
    }
    seated.add(userId.value);
    actions.add('joined:${duelId.value}:${userId.value}');
    lastAt = at;
    if (seated.length == room.size) {
      final moved = room.markFull();
      if (moved is Err<FriendDuel>) {
        return Result.err(moved.error);
      }
      room = (moved as Ok<FriendDuel>).value;
      rooms[index] = room;
      actions.add('filled:${duelId.value}:${userId.value}');
    }
    return Result.ok(room);
  }

  @override
  Future<Result<FriendDuel>> removePlayer({
    required FriendDuelId duelId,
    required UserId userId,
    required DateTime at,
  }) async {
    final failure = failWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final index = _indexOf(duelId);
    if (index < 0 || rooms[index].isDeleted) {
      return const Result.err(
        AppError.invariant('friend_duel.not_found', 'There is no such room'),
      );
    }
    var room = rooms[index];
    if (room.isSuspended) {
      return const Result.err(
        AppError.invariant('friend_duel.suspended', 'The room is suspended'),
      );
    }
    if (room.status != FriendDuelStatus.gathering &&
        room.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_leavable',
          'The room can no longer be left',
        ),
      );
    }
    final seated = players[duelId.value] ?? <String>[];
    if (!seated.remove(userId.value)) {
      return const Result.err(
        AppError.authorization(
          'friend_duel.not_member',
          'The user is not a player of the room',
        ),
      );
    }
    actions.add('left:${duelId.value}:${userId.value}');
    lastAt = at;
    if (room.status == FriendDuelStatus.awaitingApproval) {
      final moved = room.reopen();
      if (moved is Err<FriendDuel>) {
        return Result.err(moved.error);
      }
      room = (moved as Ok<FriendDuel>).value;
      rooms[index] = room;
    }
    return Result.ok(room);
  }
}
