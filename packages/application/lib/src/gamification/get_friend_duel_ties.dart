import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_tie_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

// NKtlg07a
/// One tie of a team room with the totals of its two legs.
final class FriendDuelTieView {
  /// Creates a view.
  const FriendDuelTieView({
    required this.tie,
    required this.firstTotal,
    required this.secondTotal,
  });

  /// Adds up the settled legs 1 and 2 of [tie]; the extra time is not part of
  /// the total.
  factory FriendDuelTieView.of(FriendDuelTie tie) {
    var first = 0;
    var second = 0;
    for (final leg in tie.legs) {
      if (leg.legNo <= 2 && leg.isSettled) {
        first += leg.firstPoints!;
        second += leg.secondPoints!;
      }
    }
    return FriendDuelTieView(tie: tie, firstTotal: first, secondTotal: second);
  }

  /// The tie and its legs.
  final FriendDuelTie tie;

  /// The first team's points over the settled legs 1 and 2.
  final int firstTotal;

  /// The second team's points over the settled legs 1 and 2.
  final int secondTotal;
}

/// What [GetFriendDuelTies] read.
final class FriendDuelTiesReading {
  /// Creates a reading.
  const FriendDuelTiesReading({
    required this.duel,
    required this.stageCount,
    this.ties = const <FriendDuelTieView>[],
  });

  /// The room.
  final FriendDuel duel;

  /// Stages of the room's knockout, the final included.
  final int stageCount;

  /// The drawn ties, by stage then place; empty before the first draw.
  final List<FriendDuelTieView> ties;
}

/// Use-case: reads the knockout ties of one team room (tlg07a).
///
/// **Who reads** is who reads the room (`GetFriendDuel`): every member of the
/// group, and a player who left it. Anybody else, and a room that is missing
/// or deleted, is `friend_duel.not_found`.
///
/// A drawn tie is shown to all of them with both its teams, as a knockout
/// draw is. No pick is read here.
///
/// Never throws; returns a typed [Result].
final class GetFriendDuelTies {
  /// Creates the use-case over its collaborators.
  const GetFriendDuelTies({
    required FriendDuelStore store,
    required GroupRepository groups,
    required FriendDuelTieStore ties,
  }) : _store = store,
       _groups = groups,
       _ties = ties;

  final FriendDuelStore _store;
  final GroupRepository _groups;
  final FriendDuelTieStore _ties;

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _notTeamRoom = AppError.invariant(
    'friend_duel.not_team_room',
    'Only a team room has a knockout',
  );

  /// Reads the ties of the room [duelId] for [principal].
  Future<Result<FriendDuelTiesReading>> call({
    required AuthenticatedUser principal,
    required String duelId,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final idResult = FriendDuelId.tryParse(duelId);
    if (idResult is Err<FriendDuelId>) {
      return Result.err(idResult.error);
    }
    final id = (idResult as Ok<FriendDuelId>).value;

    final found = await _store.findById(id);
    if (found is Err<FriendDuel?>) {
      return Result.err(found.error);
    }
    final duel = (found as Ok<FriendDuel?>).value;
    if (duel == null || duel.isDeleted) {
      return const Result.err(_notFound);
    }

    final membership = await _groups.findMembership(
      duel.groupId,
      principal.userId,
    );
    if (membership is Err<GroupMembership?>) {
      return Result.err(membership.error);
    }
    if ((membership as Ok<GroupMembership?>).value == null) {
      final players = await _store.playersOf(id);
      if (players is Err<List<UserId>>) {
        return Result.err(players.error);
      }
      if (!(players as Ok<List<UserId>>).value.contains(principal.userId)) {
        return const Result.err(_notFound);
      }
    }

    if (duel.mode != FriendDuelMode.teams) {
      return const Result.err(_notTeamRoom);
    }
    final stageCount = FriendDuelTiePolicy.stageCount(duel.teamCount ?? 0);
    if (!duel.status.isApproved) {
      return Result.ok(
        FriendDuelTiesReading(duel: duel, stageCount: stageCount),
      );
    }

    final read = await _ties.tiesOf(id);
    if (read is Err<List<FriendDuelTie>>) {
      return Result.err(read.error);
    }
    return Result.ok(
      FriendDuelTiesReading(
        duel: duel,
        stageCount: stageCount,
        ties: List<FriendDuelTieView>.unmodifiable([
          for (final tie in (read as Ok<List<FriendDuelTie>>).value)
            FriendDuelTieView.of(tie),
        ]),
      ),
    );
  }
}
