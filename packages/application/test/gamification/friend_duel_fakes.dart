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

  /// The seat of each player of an approved room (room id, then player id).
  final Map<String, Map<String, int>> slots = <String, Map<String, int>>{};

  /// The round order drawn for each approved room (by room id).
  final Map<String, List<int>> drawnTurns = <String, List<int>>{};

  /// Called once at the start of [approve], before it looks at the room: a
  /// test changes the room here, as a player could between the read of the
  /// players and the write of the draw.
  void Function()? beforeApprove;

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

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async {
    final failure = failFindWith;
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok(<UserId>[
      for (final seated in players[id.value] ?? const <String>[])
        UserId(seated),
    ]);
  }

  /// Makes [championOf] fail with this error.
  AppError? failChampionWith;

  @override
  Future<Result<UserId?>> championOf(FriendDuelId id) async {
    final failure = failChampionWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final champion = champions[id.value];
    return Result.ok(champion == null ? null : UserId(champion));
  }

  @override
  Future<Result<FriendDuel>> cancel({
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
    final room = rooms[index];
    if (room.isSuspended) {
      return const Result.err(
        AppError.invariant('friend_duel.suspended', 'The room is suspended'),
      );
    }
    if (room.status != FriendDuelStatus.gathering &&
        room.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_cancellable',
          'The room can no longer be cancelled',
        ),
      );
    }
    final moved = room.cancel();
    if (moved is Err<FriendDuel>) {
      return Result.err(moved.error);
    }
    final cancelled = (moved as Ok<FriendDuel>).value;
    rooms[index] = cancelled;
    actions.add('cancelled:${duelId.value}:${userId.value}');
    lastAt = at;
    return Result.ok(cancelled);
  }

  @override
  Future<Result<FriendDuel>> approve({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
    required List<H2hDrawSeat> seats,
    required List<int> turns,
  }) async {
    beforeApprove?.call();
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
    final room = rooms[index];
    if (room.isSuspended) {
      return const Result.err(
        AppError.invariant('friend_duel.suspended', 'The room is suspended'),
      );
    }
    if (room.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_awaiting_approval',
          'The room is not waiting for the owner',
        ),
      );
    }
    final seated = players[duelId.value] ?? <String>[];
    final drawn = <String>{for (final seat in seats) seat.userId.value};
    if (seated.length != drawn.length || !seated.every(drawn.contains)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.players_changed',
          'The players of the room changed after the draw',
        ),
      );
    }
    final moved = room.approve(by: by, at: at);
    if (moved is Err<FriendDuel>) {
      return Result.err(moved.error);
    }
    final running = (moved as Ok<FriendDuel>).value;
    rooms[index] = running;
    slots[duelId.value] = <String, int>{
      for (final seat in seats) seat.userId.value: seat.slot,
    };
    drawnTurns[duelId.value] = List<int>.of(turns);
    actions.add('approved:${duelId.value}:${by.value}');
    lastAt = at;
    return Result.ok(running);
  }

  @override
  Future<Result<FriendDuel>> reject({
    required FriendDuelId duelId,
    required UserId by,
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
    final room = rooms[index];
    if (room.isSuspended) {
      return const Result.err(
        AppError.invariant('friend_duel.suspended', 'The room is suspended'),
      );
    }
    if (room.status != FriendDuelStatus.awaitingApproval) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_awaiting_approval',
          'The room is not waiting for the owner',
        ),
      );
    }
    final moved = room.reject();
    if (moved is Err<FriendDuel>) {
      return Result.err(moved.error);
    }
    final rejected = (moved as Ok<FriendDuel>).value;
    rooms[index] = rejected;
    actions.add('rejected:${duelId.value}:${by.value}');
    lastAt = at;
    return Result.ok(rejected);
  }

  /// The champion of each finished room (by room id).
  final Map<String, String> champions = <String, String>{};

  UserId? _championOf(FriendDuel room) {
    final champion = champions[room.id.value];
    return champion == null ? null : UserId(champion);
  }

  @override
  Future<Result<List<FriendDuel>>> listToAdvance() async {
    final failure = failFindWith;
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok(<FriendDuel>[
      for (final room in rooms)
        if ((room.status == FriendDuelStatus.running ||
                room.status == FriendDuelStatus.finalMatch) &&
            !room.isSuspended &&
            !room.isDeleted)
          room,
    ]);
  }

  @override
  Future<Result<FriendDuel>> startFinal({required FriendDuelId duelId}) async =>
      _advance(duelId, (room) => room.startFinal());

  @override
  Future<Result<FriendDuel>> finish({
    required FriendDuelId duelId,
    required UserId champion,
  }) async {
    if (!(players[duelId.value]?.contains(champion.value) ?? false)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.champion_not_player',
          'The champion is not a player of the room',
        ),
      );
    }
    final finished = _advance(duelId, (room) => room.finish());
    if (finished is Ok<FriendDuel>) {
      champions[duelId.value] = champion.value;
    }
    return finished;
  }

  Result<FriendDuel> _advance(
    FriendDuelId duelId,
    Result<FriendDuel> Function(FriendDuel room) change,
  ) {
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
    final moved = change(rooms[index]);
    if (moved is Ok<FriendDuel>) {
      rooms[index] = moved.value;
    }
    return moved;
  }

  /// The name of each group (by group id), read by [listAll]; a group with no
  /// entry has the empty name.
  final Map<String, String> groupNames = <String, String>{};

  @override
  Future<Result<FriendDuel>> suspend({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _moderate(
    duelId: duelId,
    action: 'suspended',
    by: by,
    at: at,
    change: (room) => room.suspend(at),
  );

  @override
  Future<Result<FriendDuel>> resume({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _moderate(
    duelId: duelId,
    action: 'resumed',
    by: by,
    at: at,
    change: (room) => room.resume(),
  );

  @override
  Future<Result<FriendDuel>> delete({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) => _moderate(
    duelId: duelId,
    action: 'deleted',
    by: by,
    at: at,
    change: (room) => room.delete(at),
  );

  @override
  Future<Result<List<FriendDuelOverview>>> listAll() async {
    final failure = failFindWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final newestFirst = List<FriendDuel>.of(rooms)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Result.ok(<FriendDuelOverview>[
      for (final room in newestFirst)
        FriendDuelOverview(
          duel: room,
          groupName: groupNames[room.groupId.value] ?? '',
          memberCount: players[room.id.value]?.length ?? 0,
          championId: _championOf(room),
        ),
    ]);
  }

  @override
  Future<Result<List<FriendDuelListing>>> listByGroup({
    required GroupId groupId,
    required UserId viewer,
  }) async {
    final failure = failFindWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final newestFirst = <FriendDuel>[
      for (final room in rooms)
        if (room.groupId.value == groupId.value) room,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Result.ok(<FriendDuelListing>[
      for (final room in newestFirst)
        FriendDuelListing(
          duel: room,
          memberCount: players[room.id.value]?.length ?? 0,
          viewerSeated: players[room.id.value]?.contains(viewer.value) ?? false,
          championId: _championOf(room),
        ),
    ]);
  }

  Future<Result<FriendDuel>> _moderate({
    required FriendDuelId duelId,
    required String action,
    required UserId by,
    required DateTime at,
    required Result<FriendDuel> Function(FriendDuel room) change,
  }) async {
    final failure = failWith;
    if (failure != null) {
      return Result.err(failure);
    }
    final index = _indexOf(duelId);
    if (index < 0) {
      return const Result.err(
        AppError.invariant('friend_duel.not_found', 'There is no such room'),
      );
    }
    final moved = change(rooms[index]);
    if (moved is Err<FriendDuel>) {
      return Result.err(moved.error);
    }
    final room = (moved as Ok<FriendDuel>).value;
    rooms[index] = room;
    actions.add('$action:${duelId.value}:${by.value}');
    lastAt = at;
    return Result.ok(room);
  }
}

/// The owner seat: [owner] holds it; [fails] breaks every lookup.
final class FriendDuelOwnerSeats implements OwnerNotices {
  /// Creates the seats with [owner] as the owner.
  FriendDuelOwnerSeats(this.owner);

  /// The id of the owner.
  final String owner;

  /// Fails every seat lookup while set.
  bool fails = false;

  @override
  Future<Result<UserId?>> ownerId() async => Result.ok(UserId(owner));

  @override
  Future<Result<bool>> isOwner(UserId user) async => fails
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(user == UserId(owner));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}
