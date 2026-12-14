import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtlg10d1
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _member = 'dddddddd-0000-0000-0000-000000000001';
const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');
final _now = DateTime.utc(2026, 12, 14, 9);

/// Player [n]: 1 to 6 are team one, 7 to 12 team two; 1 and 7 lead.
UserId _p(int n) =>
    UserId('aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}');

final class _Clock implements Clock {
  @override
  DateTime nowUtc() => _now;
}

final class _Teams implements FriendDuelTeamStore {
  Map<FriendDuelTeamId, List<UserId>> rosters = {
    _one: [for (var n = 1; n <= 6; n++) _p(n)],
    _two: [for (var n = 7; n <= 12; n++) _p(n)],
  };

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok([
        for (final (id, leader) in [(_one, _p(1)), (_two, _p(7))])
          FriendDuelTeam.fromStored(
            id: id,
            duelId: duelId,
            leaderId: leader,
            name: 'Team ${id.value.substring(35)}',
            slot: null,
            createdAt: DateTime.utc(2026, 12, 2),
          ),
      ]);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(rosters);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// The first [scorers] players have 10 points each, the rest none.
final class _Strengths implements FriendDuelStrengthReader {
  int scorers = 12;

  @override
  Future<Result<Map<UserId, int>>> currentPointsOf({
    required List<UserId> players,
    required DateTime at,
  }) async => Result.ok({for (var n = 1; n <= scorers; n++) _p(n): 10});
}

final class _Starter implements FriendDuelStartStore {
  _Starter(this.room);

  final FriendDuel Function() room;
  final List<UserId> starts = [];

  @override
  Future<Result<FriendDuel>> startTeamRoom({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
  }) async {
    starts.add(by);
    return room().markFull();
  }
}

final class _Owners implements OwnerNotices {
  int told = 0;

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async {
    told++;
    return const Result.ok(null);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

FriendDuel _room() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: _p(1),
    name: 'Cup',
    size: 12,
    createdAt: DateTime.utc(2026, 12, 1),
    mode: FriendDuelMode.teams,
    teamSize: 6,
  );
  return (created as Ok<FriendDuel>).value;
}

void main() {
  late InMemoryFriendDuelStore store;
  late InMemoryGroupRepository groups;
  late _Teams teams;
  late _Strengths strengths;
  late _Starter starter;
  late _Owners owners;

  setUp(() {
    store = InMemoryFriendDuelStore()..rooms.add(_room());
    groups = InMemoryGroupRepository();
    final members = [_p(1).value, _member];
    for (var i = 0; i < members.length; i++) {
      final membership = GroupMembership.join(
        id: GroupMembershipId('22222222-2222-2222-2222-22222222222$i'),
        groupId: const GroupId(_groupId),
        userId: UserId(members[i]),
        joinedAt: DateTime.utc(2026, 12, 1),
      );
      groups.seedMembership((membership as Ok<GroupMembership>).value);
    }
    teams = _Teams();
    strengths = _Strengths();
    starter = _Starter(() => store.rooms.single);
    owners = _Owners();
  });

  Future<Result<FriendDuel>> start({bool confirmed = false, String? as}) =>
      StartFriendDuelTeamRoom(
        rooms: store,
        groups: groups,
        teams: teams,
        strengths: strengths,
        starter: starter,
        clock: _Clock(),
        owners: owners,
      ).call(
        principal: principalUser(userId: as ?? _p(1).value),
        duelId: _duelId,
        confirmed: confirmed,
      );

  String code(Result<FriendDuel> result) =>
      (result as Err<FriendDuel>).error.code;

  test('the organizer starts a balanced full room', () async {
    final result = await start();

    expect(
      (result as Ok<FriendDuel>).value.status,
      FriendDuelStatus.awaitingApproval,
    );
    expect(starter.starts, [_p(1)]);
    expect(owners.told, 1);
  });

  test('an unbalanced room starts only when confirmed', () async {
    strengths.scorers = 6;

    expect(code(await start()), 'friend_duel.unbalanced_not_confirmed');
    expect(starter.starts, isEmpty);
    expect(owners.told, 0);

    expect(await start(confirmed: true), isA<Ok<FriendDuel>>());
    expect(starter.starts, [_p(1)]);
  });

  test('refusals start nothing', () async {
    expect(code(await start(as: _member)), 'friend_duel.not_organizer');

    teams.rosters[_two] = [for (var n = 7; n <= 11; n++) _p(n)];
    expect(code(await start(confirmed: true)), 'friend_duel.not_full');

    final full = (_room().markFull() as Ok<FriendDuel>).value;
    store.rooms
      ..clear()
      ..add(full);
    expect(code(await start()), 'friend_duel.not_gathering');

    expect(starter.starts, isEmpty);
    expect(owners.told, 0);
  });
}
