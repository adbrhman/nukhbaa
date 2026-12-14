import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtlg10a
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _member = 'dddddddd-0000-0000-0000-000000000001';
const _leaver = 'aaaaaaaa-0000-0000-0000-000000000003';
const _stranger = 'cccccccc-0000-0000-0000-000000000001';
const _one = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000001');
const _two = FriendDuelTeamId('eeeeeeee-0000-0000-0000-000000000002');
final _now = DateTime.utc(2026, 12, 4, 9);

/// The six players of team [team] (1 or 2).
List<UserId> _squad(int team) => [
  for (var i = 1; i <= 6; i++)
    UserId(
      'aaaaaaaa-0000-0000-0000-${((team - 1) * 6 + i).toString().padLeft(12, '0')}',
    ),
];

final class _Clock implements Clock {
  @override
  DateTime nowUtc() => _now;
}

final class _Teams implements FriendDuelTeamStore {
  Map<FriendDuelTeamId, List<UserId>> rosters = {
    _one: _squad(1),
    _two: _squad(2),
  };
  int reads = 0;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async {
    reads++;
    return Result.ok([
      for (final id in [_one, _two])
        FriendDuelTeam.fromStored(
          id: id,
          duelId: duelId,
          leaderId: _squad(id == _one ? 1 : 2).first,
          name: 'Team ${id.value.substring(35)}',
          slot: null,
          createdAt: DateTime.utc(2026, 12, 2),
        ),
    ]);
  }

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(rosters);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Strengths implements FriendDuelStrengthReader {
  Map<UserId, int> points = {
    for (final player in _squad(1)) player: 10,
    for (final player in _squad(2)) player: 5,
  };
  AppError? failure;
  int reads = 0;
  List<UserId> asked = const <UserId>[];
  DateTime? askedAt;

  @override
  Future<Result<Map<UserId, int>>> currentPointsOf({
    required List<UserId> players,
    required DateTime at,
  }) async {
    reads++;
    asked = players;
    askedAt = at;
    final AppError? failed = failure;
    return failed != null ? Result.err(failed) : Result.ok(points);
  }
}

FriendDuel _room({FriendDuelMode mode = FriendDuelMode.teams}) {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: _squad(1).first,
    name: 'Cup',
    size: mode == FriendDuelMode.teams ? 12 : 10,
    createdAt: DateTime.utc(2026, 12, 1),
    mode: mode,
    teamSize: mode == FriendDuelMode.teams ? 6 : null,
  );
  return (created as Ok<FriendDuel>).value;
}

FriendDuel _full() => (_room().markFull() as Ok<FriendDuel>).value;

FriendDuel _approved() {
  final approved = _full().approve(
    by: const UserId('00000000-0000-4000-8341-0000000000aa'),
    at: DateTime.utc(2026, 12, 3),
  );
  return (approved as Ok<FriendDuel>).value;
}

void main() {
  late InMemoryFriendDuelStore store;
  late InMemoryGroupRepository groups;
  late _Teams teams;
  late _Strengths strengths;

  setUp(() {
    store = InMemoryFriendDuelStore()..rooms.add(_room());
    store.players[_duelId] = <String>[_leaver];
    final membership = GroupMembership.join(
      id: const GroupMembershipId('22222222-2222-2222-2222-222222222221'),
      groupId: const GroupId(_groupId),
      userId: const UserId(_member),
      joinedAt: DateTime.utc(2026, 12, 1),
    );
    groups = InMemoryGroupRepository()
      ..seedMembership((membership as Ok<GroupMembership>).value);
    teams = _Teams();
    strengths = _Strengths();
  });

  void put(FriendDuel room) => store.rooms
    ..clear()
    ..add(room);

  Future<Result<FriendDuelBalance?>> read([String userId = _member]) =>
      GetFriendDuelBalance(
        store: store,
        groups: groups,
        teams: teams,
        strengths: strengths,
        clock: _Clock(),
      ).call(
        principal: principalUser(userId: userId),
        duelId: _duelId,
      );

  FriendDuelBalance? ok(Result<FriendDuelBalance?> result) =>
      (result as Ok<FriendDuelBalance?>).value;

  String code(Result<FriendDuelBalance?> result) =>
      (result as Err<FriendDuelBalance?>).error.code;

  test('a member reads the balance of a gathering room', () async {
    final balance = ok(await read())!;

    expect(balance.percent, 50);
    expect(balance.weakest, _two);
    expect(balance.strongest, _one);
    expect(balance.isUnbalanced, isTrue);
    expect(strengths.reads, 1);
    expect(strengths.asked, [..._squad(1), ..._squad(2)]);
    expect(strengths.askedAt, _now);
  });

  test('a full room waiting for the owner is read too', () async {
    put(_full());

    expect(ok(await read())!.percent, 50);
  });

  test('a player with no place in the month brings nothing', () async {
    strengths.points = {_squad(1).first: 12, _squad(2).first: 9};

    final balance = ok(await read())!;

    expect(balance.percent, 75);
    expect(balance.weakest, _two);
  });

  test('one team alone has nothing to be compared with', () async {
    teams.rosters = {_one: _squad(1)};

    expect(ok(await read()), isNull);
    expect(strengths.reads, 0);
  });

  test('an approved room shows no balance and reads no team', () async {
    put(_approved());

    expect(ok(await read()), isNull);
    expect(teams.reads, 0);
    expect(strengths.reads, 0);
  });

  test('a player who left the group still reads it', () async {
    expect(ok(await read(_leaver)), isNotNull);
  });

  test('anybody else is told there is no such room', () async {
    expect(code(await read(_stranger)), 'friend_duel.not_found');
    expect(teams.reads, 0);
  });

  test('an individual room has no teams to balance', () async {
    put(_room(mode: FriendDuelMode.individual));

    expect(code(await read()), 'friend_duel.not_team_room');
  });

  test('a failed read of the points is returned as it is', () async {
    strengths.failure = const AppError.transient('db.down', 'down');

    expect(code(await read()), 'db.down');
  });
}
