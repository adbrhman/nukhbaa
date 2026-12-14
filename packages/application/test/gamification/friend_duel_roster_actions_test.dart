import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtlg10c2
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _member = 'dddddddd-0000-0000-0000-000000000001';
const _stranger = 'cccccccc-0000-0000-0000-000000000001';
const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');
final _now = DateTime.utc(2026, 12, 14, 9);

/// Player [n]: 1 to 6 start in team one, 7 to 12 in team two; 1 and 7 lead.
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

final class _Roster implements FriendDuelRosterStore {
  _Roster(this.room);

  final FriendDuel Function() room;
  final List<Map<UserId, FriendDuelTeamId>> writes = [];

  @override
  Future<Result<FriendDuel>> placePlayers({
    required FriendDuelId duelId,
    required Map<UserId, FriendDuelTeamId> placements,
    required DateTime at,
  }) async {
    writes.add(placements);
    return Result.ok(room());
  }
}

/// Team one's players have 10 points each, team two's have none.
final class _Strengths implements FriendDuelStrengthReader {
  AppError? failure;

  @override
  Future<Result<Map<UserId, int>>> currentPointsOf({
    required List<UserId> players,
    required DateTime at,
  }) async {
    final AppError? failed = failure;
    return failed != null
        ? Result.err(failed)
        : Result.ok({for (var n = 1; n <= 6; n++) _p(n): 10});
  }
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

FriendDuel _approved() {
  final full = (_room().markFull() as Ok<FriendDuel>).value;
  final approved = full.approve(
    by: const UserId('00000000-0000-4000-8341-0000000000aa'),
    at: DateTime.utc(2026, 12, 3),
  );
  return (approved as Ok<FriendDuel>).value;
}

void main() {
  late InMemoryFriendDuelStore store;
  late InMemoryGroupRepository groups;
  late _Teams teams;
  late _Roster roster;
  late _Strengths strengths;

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
    roster = _Roster(() => store.rooms.single);
    strengths = _Strengths();
  });

  Future<Result<FriendDuel>> move(
    int player,
    FriendDuelTeamId team, {
    int? swapWith,
    String? as,
  }) =>
      MoveFriendDuelTeamPlayer(
        rooms: store,
        groups: groups,
        teams: teams,
        roster: roster,
        clock: _Clock(),
      ).call(
        principal: principalUser(userId: as ?? _p(1).value),
        duelId: _duelId,
        userId: _p(player).value,
        teamId: team.value,
        swapWith: swapWith == null ? null : _p(swapWith).value,
      );

  Future<Result<FriendDuel>> distribute() =>
      DistributeFriendDuelTeams(
        rooms: store,
        groups: groups,
        teams: teams,
        roster: roster,
        strengths: strengths,
        clock: _Clock(),
      ).call(
        principal: principalUser(userId: _p(1).value),
        duelId: _duelId,
      );

  String code(Result<FriendDuel> result) =>
      (result as Err<FriendDuel>).error.code;

  test('the organizer moves a player into a free place', () async {
    teams.rosters[_two] = [for (var n = 7; n <= 11; n++) _p(n)];

    expect(await move(2, _two), isA<Ok<FriendDuel>>());
    expect(roster.writes, [
      {_p(2): _two},
    ]);
  });

  test('into a full team the move is a swap', () async {
    expect(code(await move(2, _two)), 'friend_duel.team_full');
    expect(roster.writes, isEmpty);

    expect(await move(2, _two, swapWith: 8), isA<Ok<FriendDuel>>());
    expect(roster.writes, [
      {_p(2): _two, _p(8): _one},
    ]);
  });

  test('a player already there changes nothing', () async {
    expect(await move(2, _one), isA<Ok<FriendDuel>>());
    expect(roster.writes, isEmpty);
  });

  test('refusals write nothing', () async {
    expect(code(await move(2, _two, as: _member)), 'friend_duel.not_organizer');
    expect(code(await move(2, _two, as: _stranger)), 'friend_duel.not_found');
    expect(code(await move(7, _one)), 'friend_duel.leader_cannot_leave');
    expect(
      code(await move(2, _two, swapWith: 7)),
      'friend_duel.leader_cannot_leave',
    );
    expect(code(await move(99, _two)), 'friend_duel.not_member');
    store.rooms
      ..clear()
      ..add(_approved());
    expect(code(await move(2, _two)), 'friend_duel.teams_locked');
    expect(roster.writes, isEmpty);
  });

  // NKtlg10e2
  test('a started room is locked, even before its approval', () async {
    final started = (_room().markFull() as Ok<FriendDuel>).value;
    store.rooms
      ..clear()
      ..add(started);

    expect(code(await move(2, _two, swapWith: 8)), 'friend_duel.teams_locked');
    expect(code(await distribute()), 'friend_duel.teams_locked');
    expect(roster.writes, isEmpty);
  });

  test('distributing writes only who changes team', () async {
    expect(await distribute(), isA<Ok<FriendDuel>>());
    expect(roster.writes, [
      {
        _p(2): _two,
        _p(4): _two,
        _p(6): _two,
        _p(8): _one,
        _p(9): _one,
        _p(11): _one,
      },
    ]);
  });

  test('an already distributed room is not written again', () async {
    teams.rosters = {
      _one: [
        for (final n in const [1, 3, 5, 8, 9, 11]) _p(n),
      ],
      _two: [
        for (final n in const [7, 2, 4, 6, 10, 12]) _p(n),
      ],
    };

    expect(await distribute(), isA<Ok<FriendDuel>>());
    expect(roster.writes, isEmpty);
  });

  test('a failed read of the points writes nothing', () async {
    strengths.failure = const AppError.transient('db.down', 'down');

    expect(code(await distribute()), 'db.down');
    expect(roster.writes, isEmpty);
  });
}
