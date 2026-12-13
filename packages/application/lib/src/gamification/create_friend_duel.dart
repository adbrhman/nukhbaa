import 'package:application/src/common/clock.dart';
import 'package:application/src/common/id_generator.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: a member of a group opens a friend duel room for the members of
/// that group (docs/handoff/friends-duels-plan.md, fdl06).
///
/// Any signed-in user ([PlatformRole.user] and above) who is a member of the
/// group may open a room, with a name of 1 to 80 characters. The size counts
/// players: even, 10 to 20 in an individual room; in a team room, teams times
/// [FriendDuel.teamSize]. The creator is the principal, never a request
/// field. The room is born `gathering`; an individual room with its creator
/// already in it, both written in one transaction. The organizer of a team
/// room is seated when he opens his team.
///
/// One unfinished room per creator is the database's rule (a unique index),
/// so two requests racing cannot both pass: the store reports it as
/// `friend_duel.creator_has_open_room`. The owner's `friend_duel` switch
/// (fdl15) is checked by the route, not here.
///
/// Never throws; returns a typed [Result].
final class CreateFriendDuel {
  /// Creates the use-case over its collaborators.
  const CreateFriendDuel({
    required GroupRepository groups,
    required FriendDuelStore store,
    required IdGenerator idGenerator,
    required Clock clock,
  }) : _groups = groups,
       _store = store,
       _idGenerator = idGenerator,
       _clock = clock;

  final GroupRepository _groups;
  final FriendDuelStore _store;
  final IdGenerator _idGenerator;
  final Clock _clock;

  /// Opens a room named [name] with [size] seats in [groupId], for
  /// [principal]. A team room also names its [teamSize].
  Future<Result<FriendDuel>> call({
    required AuthenticatedUser principal,
    required GroupId groupId,
    required String name,
    required int size,
    FriendDuelMode mode = FriendDuelMode.individual,
    int? teamSize,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final idResult = FriendDuelId.tryParse(_idGenerator.newUuid());
    if (idResult is Err<FriendDuelId>) {
      return Result.err(idResult.error);
    }

    // The input is checked before the database is read.
    final created = FriendDuel.create(
      id: (idResult as Ok<FriendDuelId>).value,
      groupId: groupId,
      creatorId: principal.userId,
      name: name,
      size: size,
      createdAt: _clock.nowUtc(),
      mode: mode,
      teamSize: teamSize,
    );
    if (created is Err<FriendDuel>) {
      return Result.err(created.error);
    }
    final duel = (created as Ok<FriendDuel>).value;

    final membership = await _groups.findMembership(groupId, principal.userId);
    if (membership is Err<GroupMembership?>) {
      return Result.err(membership.error);
    }
    if ((membership as Ok<GroupMembership?>).value == null) {
      return const Result.err(
        AppError.authorization(
          'friend_duel.not_group_member',
          'Only a member of the group can open a room in it',
        ),
      );
    }

    final saved = await _store.createWithCreator(duel);
    return switch (saved) {
      Ok<void>() => Result.ok(duel),
      Err<void>(:final error) => Result.err(error),
    };
  }
}
