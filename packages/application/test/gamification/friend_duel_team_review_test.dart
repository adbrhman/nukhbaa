import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtmd06
String _u(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

String _t(int n) => 'cccccccc-0000-0000-0000-${n.toString().padLeft(12, '0')}';

const _owner = '00000000-0000-4000-8341-0000000000aa';
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';

final class _Owners implements OwnerNotices {
  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(user == const UserId(_owner));

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// The full teams of a room of [count] teams of six.
final class _Teams implements FriendDuelTeamStore {
  _Teams(this.rooms, {required int count}) {
    for (var t = 0; t < count; t++) {
      final players = [for (var p = 1; p <= 6; p++) UserId(_u(t * 6 + p))];
      final id = FriendDuelTeamId(_t(t + 1));
      teams.add(
        FriendDuelTeam.fromStored(
          id: id,
          duelId: const FriendDuelId(_duelId),
          leaderId: players.first,
          name: 'Team $t',
          slot: null,
          createdAt: DateTime.utc(2026, 7, 2),
        ),
      );
      rosters[id] = players;
    }
  }

  final InMemoryFriendDuelStore rooms;
  final List<FriendDuelTeam> teams = [];
  final Map<FriendDuelTeamId, List<UserId>> rosters = {};
  List<FriendDuelTeamSeat>? seats;
  List<int>? turns;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok([
        for (final team in teams)
          // NKtlg13b: once drawn, a team sits in its seat.
          if (seats == null)
            team
          else
            FriendDuelTeam.fromStored(
              id: team.id,
              duelId: team.duelId,
              leaderId: team.leaderId,
              name: team.name,
              slot: seats!.firstWhere((seat) => seat.teamId == team.id).slot,
              createdAt: team.createdAt,
            ),
      ]);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(rosters);

  @override
  Future<Result<FriendDuel>> approveTeamRoom({
    required FriendDuelId duelId,
    required UserId by,
    required DateTime at,
    required List<FriendDuelTeamSeat> seats,
    required List<int> turns,
  }) async {
    this.seats = seats;
    this.turns = turns;
    final running = rooms.rooms.single.approve(by: by, at: at);
    rooms.rooms[0] = (running as Ok<FriendDuel>).value;
    return Result.ok(rooms.rooms.single);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

// NKtlg13b
final class _Sheets implements FriendDuelSheetReader {
  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      const Result.ok(
        FriendDuelSheet(
          members: <H2hMember>[],
          rounds: <H2hRoundRef>[],
          lockedRounds: <int>{},
          settledRounds: <int>{},
          scores: <H2hRoundScore>[],
        ),
      );

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

final class _Ties implements FriendDuelTieStore {
  _Ties({this.fails = false});

  final bool fails;
  final List<FriendDuelTie> stored = <FriendDuelTie>[];

  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async =>
      Result.ok(List<FriendDuelTie>.of(stored));

  @override
  Future<Result<void>> addStage({
    required FriendDuelId duelId,
    required List<FriendDuelTie> ties,
    required DateTime at,
  }) async {
    if (fails) {
      return const Result.err(
        AppError.transient('friend_duel.tie_refused', 'The write failed'),
      );
    }
    stored.addAll(ties);
    return const Result.ok(null);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

final class _Months implements FriendDuelMonthReader {
  @override
  Future<Result<Map<UserId, int>>> monthlyPointsOf({
    required FriendDuel duel,
    required List<UserId> players,
    required int roundNo,
  }) async => const Result.ok(<UserId, int>{});
}

final class _Ids implements IdGenerator {
  int _next = 0;

  @override
  String newUuid() =>
      'bbbbbbbb-0000-4000-8000-${(++_next).toString().padLeft(12, '0')}';
}

FriendDuel _room({required int teams}) {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_u(1)),
    name: 'Cup',
    size: teams * 6,
    createdAt: DateTime.utc(2026, 7, 1),
    mode: FriendDuelMode.teams,
    teamSize: 6,
  );
  return (created as Ok<FriendDuel>).value;
}

({InMemoryFriendDuelStore rooms, _Teams teams}) _full({int count = 2}) {
  final full = _room(teams: count).markFull() as Ok<FriendDuel>;
  final rooms = InMemoryFriendDuelStore()..rooms.add(full.value);
  return (rooms: rooms, teams: _Teams(rooms, count: count));
}

Future<Result<FriendDuel>> _approve(
  InMemoryFriendDuelStore rooms,
  FriendDuelTeamStore? teams,
) =>
    ReviewFriendDuel(
      store: rooms,
      owners: _Owners(),
      clock: FakeClock(),
      random: Random(7),
      teams: teams,
    ).call(
      principal: principalUser(userId: _owner, role: PlatformRole.admin),
      duelId: _duelId,
      decision: FriendDuelReviewDecision.approve,
    );

Future<Result<FriendDuel>> _approveDrawing(
  ({InMemoryFriendDuelStore rooms, _Teams teams}) h,
  _Ties ties,
) =>
    ReviewFriendDuel(
      store: h.rooms,
      owners: _Owners(),
      clock: FakeClock(),
      random: Random(7),
      teams: h.teams,
      knockout: AdvanceFriendDuelKnockout(
        store: h.rooms,
        sheets: _Sheets(),
        teams: h.teams,
        ties: ties,
        months: _Months(),
        clock: FakeClock(),
        ids: _Ids(),
        random: Random(7),
      ),
    ).call(
      principal: principalUser(userId: _owner, role: PlatformRole.admin),
      duelId: _duelId,
      decision: FriendDuelReviewDecision.approve,
    );

String _code<T>(Result<T> result) => (result as Err<T>).error.code;

void main() {
  group('ReviewFriendDuel of a team room', () {
    test('the draw seats the teams and the room runs', () async {
      final h = _full(count: 4);
      final result = await _approve(h.rooms, h.teams);
      expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.running);
      expect(h.teams.seats!.map((s) => s.slot), [0, 1, 2, 3]);
      expect(
        h.teams.seats!.map((s) => s.teamId).toSet(),
        h.teams.teams.map((t) => t.id).toSet(),
      );
      expect(h.teams.turns!.toSet(), {1, 2, 3});
    });

    test('two teams play one round', () async {
      final h = _full();
      await _approve(h.rooms, h.teams);
      expect(h.teams.turns, [1]);
    });

    test('a short team or one without its leader is not drawn', () async {
      final short = _full();
      short.teams.rosters.values.first.removeLast();
      expect(
        _code(await _approve(short.rooms, short.teams)),
        'friend_duel.not_full',
      );
      expect(short.teams.seats, isNull);

      final headless = _full();
      headless.teams.rosters.values.first[0] = UserId(_u(99));
      expect(
        _code(await _approve(headless.rooms, headless.teams)),
        'friend_duel.not_full',
      );
    });

    // NKtlg13b
    test('the first stage is drawn at the approval', () async {
      final h = _full(count: 4);
      final ties = _Ties();
      final result = await _approveDrawing(h, ties);
      expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.running);
      expect(ties.stored.map((tie) => tie.stage).toSet(), {1});
      expect(ties.stored, hasLength(2));
      for (final tie in ties.stored) {
        expect(tie.legs.map((leg) => leg.roundNo), [1, 2]);
      }
    });

    test('a failed draw leaves the approval standing', () async {
      final h = _full(count: 4);
      final ties = _Ties(fails: true);
      final result = await _approveDrawing(h, ties);
      expect((result as Ok<FriendDuel>).value.status, FriendDuelStatus.running);
      expect(ties.stored, isEmpty);
    });

    test('refused without the team store', () async {
      final h = _full();
      expect(
        _code(await _approve(h.rooms, null)),
        'friend_duel.teams_unavailable',
      );
      expect(h.rooms.rooms.single.status, FriendDuelStatus.awaitingApproval);
    });
  });

  group('a team room through the individual doors', () {
    test('join and leave are refused', () async {
      final membership = GroupMembership.join(
        id: GroupMembershipId(_t(100)),
        groupId: const GroupId(_groupId),
        userId: UserId(_u(50)),
        joinedAt: DateTime.utc(2026, 7, 1),
      );
      final groups = InMemoryGroupRepository()
        ..seedMembership((membership as Ok<GroupMembership>).value);
      final rooms = InMemoryFriendDuelStore()..rooms.add(_room(teams: 2));
      final player = principalUser(userId: _u(50));

      final joined = await JoinFriendDuel(
        groups: groups,
        store: rooms,
        clock: FakeClock(),
        owners: _Owners(),
      ).call(principal: player, duelId: _duelId);
      expect(_code(joined), 'friend_duel.team_room');

      final left = await LeaveFriendDuel(
        store: rooms,
        clock: FakeClock(),
      ).call(principal: player, duelId: _duelId);
      expect(_code(left), 'friend_duel.team_room');
    });
  });
}
