import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The words of the owner's notice for a room that filled (fdl14).
({String title, String body}) friendDuelFullText(FriendDuel duel) => (
  title: 'غرفة تحدٍّ تنتظر موافقتك',
  body:
      'اكتمل عدد غرفة «${duel.name}» (اللاعبون: ${duel.size}) '
      'وتنتظر موافقتك.',
);

/// Use-case: a member of a group takes a seat in a friend duel room of that
/// group while it is still gathering (docs/handoff/friends-duels-plan.md,
/// fdl07).
///
/// The player is the principal, never a request field. A room the caller
/// cannot see -- missing, deleted, or of a group they are not in -- is
/// `friend_duel.not_found` for all three, so a stranger learns nothing about
/// it. A suspended room takes no players (`friend_duel.suspended`), nor does
/// one that is no longer gathering (`friend_duel.not_gathering`).
///
/// A team room is refused (`friend_duel.team_room`): its players are added
/// by their team's leader (`AddFriendDuelTeamMember`).
///
/// Whether the seat is the last one is the store's to decide, in the same
/// transaction as the seat: it moves a full room to
/// [FriendDuelStatus.awaitingApproval] and the returned room shows it. A
/// full room, and a player who is already in it, are refused by the store
/// (`friend_duel.room_full`, `friend_duel.already_member`).
///
/// The seat that fills the room tells the owners (fdl14). A notice that
/// fails never fails the join: the seat is already taken.
///
/// Never throws; returns a typed [Result].
final class JoinFriendDuel {
  /// Creates the use-case over its collaborators.
  const JoinFriendDuel({
    required GroupRepository groups,
    required FriendDuelStore store,
    required Clock clock,
    required OwnerNotices owners,
  }) : _groups = groups,
       _store = store,
       _clock = clock,
       _owners = owners;

  final GroupRepository _groups;
  final FriendDuelStore _store;
  final Clock _clock;
  final OwnerNotices _owners;

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _suspended = AppError.invariant(
    'friend_duel.suspended',
    'The room is suspended',
  );

  static const AppError _teamRoom = AppError.invariant(
    'friend_duel.team_room',
    'A team room is joined and left through its teams',
  );

  static const AppError _notGathering = AppError.invariant(
    'friend_duel.not_gathering',
    'The room is not gathering players',
  );

  /// Seats [principal] in the room [duelId]; returns the room as stored
  /// after the seat.
  Future<Result<FriendDuel>> call({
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
      return const Result.err(_notFound);
    }

    if (duel.isSuspended) {
      return const Result.err(_suspended);
    }
    // NKtmd06: a team room seats its players through their leaders.
    if (duel.mode == FriendDuelMode.teams) {
      return const Result.err(_teamRoom);
    }
    if (duel.status != FriendDuelStatus.gathering) {
      return const Result.err(_notGathering);
    }

    final seated = await _store.addPlayer(
      duelId: id,
      userId: principal.userId,
      at: _clock.nowUtc(),
    );
    if (seated is Ok<FriendDuel> &&
        seated.value.status == FriendDuelStatus.awaitingApproval) {
      final text = friendDuelFullText(seated.value);
      await _owners.tell(title: text.title, body: text.body);
    }
    return seated;
  }
}
