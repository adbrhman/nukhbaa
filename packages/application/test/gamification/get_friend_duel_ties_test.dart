import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtlg07a
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _member = 'dddddddd-0000-0000-0000-000000000001';
const _leaver = 'aaaaaaaa-0000-0000-0000-000000000003';
const _stranger = 'cccccccc-0000-0000-0000-000000000001';
const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');

FriendDuel _room({FriendDuelMode mode = FriendDuelMode.teams}) {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: const UserId('aaaaaaaa-0000-0000-0000-000000000001'),
    name: 'Cup',
    size: mode == FriendDuelMode.teams ? 12 : 10,
    createdAt: DateTime.utc(2026, 12, 1),
    mode: mode,
    teamSize: mode == FriendDuelMode.teams ? 6 : null,
  );
  return (created as Ok<FriendDuel>).value;
}

FriendDuel _approved() {
  final full = (_room().markFull() as Ok<FriendDuel>).value;
  final approved = full.approve(
    by: const UserId('00000000-0000-4000-8341-0000000000aa'),
    at: DateTime.utc(2026, 12, 5),
  );
  return (approved as Ok<FriendDuel>).value;
}

/// Both legs and the extra time settled.
const _tie = FriendDuelTie(
  id: FriendDuelTieId('dddddddd-0000-4000-8000-000000000001'),
  stage: 1,
  place: 0,
  firstTeamId: _one,
  secondTeamId: _two,
  winnerTeamId: _two,
  decidedBy: FriendDuelTieDecidedBy.extraTime,
  legs: [
    FriendDuelTieLeg(
      legNo: 1,
      roundNo: 1,
      hostTeamId: _one,
      firstPoints: 8,
      secondPoints: 5,
    ),
    FriendDuelTieLeg(
      legNo: 2,
      roundNo: 2,
      hostTeamId: _two,
      firstPoints: 4,
      secondPoints: 7,
    ),
    FriendDuelTieLeg(
      legNo: 3,
      roundNo: 3,
      hostTeamId: null,
      firstPoints: 1,
      secondPoints: 2,
    ),
  ],
);

final class _Ties implements FriendDuelTieStore {
  AppError? failure;
  int reads = 0;

  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async {
    reads++;
    final AppError? failed = failure;
    return failed != null ? Result.err(failed) : const Result.ok([_tie]);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

void main() {
  late InMemoryFriendDuelStore store;
  late InMemoryGroupRepository groups;
  late _Ties ties;

  setUp(() {
    store = InMemoryFriendDuelStore()..rooms.add(_approved());
    store.players[_duelId] = <String>[_leaver];
    final membership = GroupMembership.join(
      id: const GroupMembershipId('22222222-2222-2222-2222-222222222221'),
      groupId: const GroupId(_groupId),
      userId: const UserId(_member),
      joinedAt: DateTime.utc(2026, 12, 1),
    );
    groups = InMemoryGroupRepository()
      ..seedMembership((membership as Ok<GroupMembership>).value);
    ties = _Ties();
  });

  Future<Result<FriendDuelTiesReading>> read(String userId) =>
      GetFriendDuelTies(store: store, groups: groups, ties: ties).call(
        principal: principalUser(userId: userId),
        duelId: _duelId,
      );

  FriendDuelTiesReading ok(Result<FriendDuelTiesReading> result) =>
      (result as Ok<FriendDuelTiesReading>).value;

  String code(Result<FriendDuelTiesReading> result) =>
      (result as Err<FriendDuelTiesReading>).error.code;

  test(
    'a member reads the ties, the totals leaving out the extra time',
    () async {
      final reading = ok(await read(_member));

      expect(reading.stageCount, 1);
      final view = reading.ties.single;
      expect(view.firstTotal, 12);
      expect(view.secondTotal, 12);
      expect(view.tie.winnerTeamId, _two);
    },
  );

  test('a player who left the group still reads them', () async {
    expect(ok(await read(_leaver)).ties, hasLength(1));
  });

  test('anybody else is told there is no such room', () async {
    expect(code(await read(_stranger)), 'friend_duel.not_found');
    expect(ties.reads, 0);
  });

  test('a room not approved yet has no tie, and none is asked for', () async {
    store.rooms
      ..clear()
      ..add(_room());

    final reading = ok(await read(_member));

    expect(reading.ties, isEmpty);
    expect(reading.stageCount, 1);
    expect(ties.reads, 0);
  });

  test('an individual room has no knockout', () async {
    store.rooms
      ..clear()
      ..add(_room(mode: FriendDuelMode.individual));

    expect(code(await read(_member)), 'friend_duel.not_team_room');
  });

  test('a failed read of the ties is returned as it is', () async {
    ties.failure = const AppError.transient('db.down', 'down');

    expect(code(await read(_member)), 'db.down');
  });
}
