import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtmd09d3
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _groupOnly = 'dddddddd-0000-0000-0000-000000000001';

/// Player [n] of 1 .. 24; team `t` holds the six from `(t - 1) * 6 + 1`.
String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuelTeamId _team(int t) =>
    FriendDuelTeamId('eeeeeeee-0000-0000-0000-00000000000$t');

int _teamOfPlayer(int n) => (n - 1) ~/ 6 + 1;

final _rosters = <FriendDuelTeamId, List<UserId>>{
  for (var t = 1; t <= 4; t++)
    _team(t): [for (var i = 1; i <= 6; i++) UserId(_p((t - 1) * 6 + i))],
};

final _teamList = <FriendDuelTeam>[
  for (var t = 1; t <= 4; t++)
    FriendDuelTeam.fromStored(
      id: _team(t),
      duelId: const FriendDuelId(_duelId),
      leaderId: UserId(_p((t - 1) * 6 + 1)),
      name: 'Team $t',
      slot: t - 1,
      createdAt: DateTime.utc(2026, 12, 2),
    ),
];

/// Four teams of six, approved.
FriendDuel _running() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_p(1)),
    name: 'Cup',
    size: 24,
    createdAt: DateTime.utc(2026, 12, 1),
    mode: FriendDuelMode.teams,
    teamSize: 6,
  );
  final full = (created as Ok<FriendDuel>).value.markFull();
  final approved = (full as Ok<FriendDuel>).value.approve(
    by: const UserId('00000000-0000-4000-8341-0000000000aa'),
    at: DateTime.utc(2026, 12, 5),
  );
  return (approved as Ok<FriendDuel>).value;
}

DateTime _kickoff(int round) => DateTime.utc(2026, 12, 5 + round, 18);

/// Rounds 1 .. 3 of the round-robin and the final (4). [locked] rounds have
/// started and [settled] of them are in; every player of team `t` scores `t`
/// points in each locked round.
FriendDuelSheet _sheet({required int locked, required int settled}) =>
    FriendDuelSheet(
      members: const <H2hMember>[],
      rounds: [
        for (var n = 1; n <= 4; n++)
          H2hRoundRef(number: n, day: DateTime.utc(2026, 12, 5 + n)),
      ],
      lockedRounds: {for (var n = 1; n <= locked; n++) n},
      settledRounds: {for (var n = 1; n <= settled; n++) n},
      scores: [
        for (var n = 1; n <= locked; n++)
          for (var i = 1; i <= 24; i++)
            H2hRoundScore(
              userId: UserId(_p(i)),
              round: n,
              points: _teamOfPlayer(i),
              exactCount: 0,
              predictedCount: 1,
            ),
      ],
      turns: const <int>[1, 2, 3],
      firstKickoffs: {for (var n = 1; n <= locked; n++) n: _kickoff(n)},
      fixtureCounts: {for (var n = 1; n <= 4; n++) n: 5},
    );

final class _Sheets implements FriendDuelSheetReader {
  FriendDuelSheet sheet = _sheet(locked: 0, settled: 0);

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

  /// Team three's players score more in the final than anybody.
  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async => Result.ok([
    for (final player in players)
      FriendDuelFinalist(
        userId: player,
        finalPoints: _rosters[_team(3)]!.contains(player) ? 9 : 3,
        finalPredicted: 1,
        roomCorrect: 0,
        monthlyRank: null,
      ),
  ]);
}

final class _Teams implements FriendDuelTeamStore {
  Map<FriendDuelTeamId, List<UserId>> rosters = _rosters;
  FriendDuelTeamId? champion;
  AppError? failChampion;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(_teamList);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(rosters);

  @override
  Future<Result<FriendDuelTeamId?>> championTeamOf(FriendDuelId duelId) async {
    final AppError? failure = failChampion;
    return failure != null ? Result.err(failure) : Result.ok(champion);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async => const Result.ok(<UserId, WeeklyLeagueMemberProfile>{});
}

/// The team that meets team [t] in [round] under the drawn seats.
FriendDuelTeamId _opponentOf(int t, int round) {
  final scheduled = FriendDuelTeamPolicy.schedule(
    seats: [
      for (var n = 1; n <= 4; n++)
        FriendDuelTeamSeat(teamId: _team(n), slot: n - 1),
    ],
    turns: const <int>[1, 2, 3],
  );
  final pairing = (scheduled as Ok<List<FriendDuelTeamPairing>>).value
      .singleWhere(
        (p) =>
            p.round == round && (p.first == _team(t) || p.second == _team(t)),
      );
  return pairing.first == _team(t) ? pairing.second : pairing.first;
}

void main() {
  late InMemoryFriendDuelStore store;
  late InMemoryGroupRepository groups;
  late _Sheets sheets;
  late _Teams teams;
  late DateTime now;

  setUp(() {
    store = InMemoryFriendDuelStore()..rooms.add(_running());
    store.players[_duelId] = <String>[for (var i = 1; i <= 24; i++) _p(i)];
    groups = InMemoryGroupRepository();
    final membership = GroupMembership.join(
      id: const GroupMembershipId('22222222-2222-2222-2222-222222222222'),
      groupId: const GroupId(_groupId),
      userId: const UserId(_groupOnly),
      joinedAt: DateTime.utc(2026, 12, 1),
    );
    groups.seedMembership((membership as Ok<GroupMembership>).value);
    sheets = _Sheets();
    teams = _Teams();
    now = _kickoff(1).subtract(const Duration(hours: 1));
  });

  Future<Result<FriendDuelReading>> read(String userId) =>
      GetFriendDuel(
        store: store,
        teams: teams,
        sheets: sheets,
        groups: groups,
        profiles: _Profiles(),
        clock: FakeClock(now),
      ).call(
        principal: principalUser(userId: userId),
        duelId: _duelId,
      );

  Future<FriendDuelReading> ok(String userId) async =>
      (await read(userId) as Ok<FriendDuelReading>).value;

  Future<String> code(String userId) async =>
      (await read(userId) as Err<FriendDuelReading>).error.code;

  /// Moves the stored room to its final, then finishes it.
  void finishRoom() {
    final inFinal = store.rooms.single.startFinal();
    final finished = (inFinal as Ok<FriendDuel>).value.finish();
    store.rooms[0] = (finished as Ok<FriendDuel>).value;
  }

  test('before the first kickoff the opponent team is secret', () async {
    sheets.sheet = _sheet(locked: 1, settled: 0);

    final reading = await ok(_p(1));

    expect(reading.isMember, isTrue);
    expect(reading.teamRounds.map((r) => r.round), [1, 2, 3]);
    final first = reading.teamRounds.first;
    expect(first.status, FriendDuelRoundStatus.live);
    expect(first.opponentHidden, isTrue);
    expect(first.match, isNull);
    expect(first.ownPoints, 6);
    expect(first.revealsAt, _kickoff(1));
    expect(reading.teamRounds.last.opponentHidden, isTrue);
    expect(reading.teamRounds.last.ownPoints, isNull);
    expect(reading.teamPlacings.map((s) => s.leaguePoints), [0, 0, 0, 0]);
    expect(reading.teamFinal, isNull);
    expect(reading.rounds, isEmpty);
    expect(reading.placings, isEmpty);
    expect(reading.finalMatch, isNull);
  });

  test('from the first kickoff the team match is shown', () async {
    sheets.sheet = _sheet(locked: 1, settled: 0);
    now = _kickoff(1);

    final first = (await ok(_p(7))).teamRounds.first;

    expect(first.opponentHidden, isFalse);
    expect(first.match!.opponentId, _opponentOf(2, 1));
    expect(first.match!.points, 12);
  });

  test('the settled rounds make the table and name the finalists', () async {
    sheets.sheet = _sheet(locked: 4, settled: 3);

    final reading = await ok(_p(1));

    expect(reading.teamPlacings.map((s) => s.teamId), [
      _team(4),
      _team(3),
      _team(2),
      _team(1),
    ]);
    expect(reading.teamPlacings.first.pointsFor, 72);
    final decider = reading.teamFinal!;
    expect(decider.round, 4);
    expect(decider.first, _team(4));
    expect(decider.second, _team(3));
    expect(decider.status, FriendDuelRoundStatus.live);
    expect(decider.decision, isNull);
    expect(reading.championTeamId, isNull);
  });

  test('a finished room names the stored champion team', () async {
    finishRoom();
    sheets.sheet = _sheet(locked: 4, settled: 4);
    teams.champion = _team(4);

    final reading = await ok(_p(1));

    expect(reading.teamFinal!.decision!.winner, _team(3));
    expect(
      reading.teamFinal!.decision!.outcome,
      FriendDuelTeamFinalOutcome.points,
    );
    expect(reading.championTeamId, _team(4));
    expect(reading.championId, isNull);
  });

  test('a member who does not play sees the table, not the rounds', () async {
    sheets.sheet = _sheet(locked: 1, settled: 1);

    final reading = await ok(_groupOnly);

    expect(reading.isMember, isFalse);
    expect(reading.teamPlacings, hasLength(4));
    expect(reading.teamRounds, isEmpty);
  });

  test('a team short of a player is refused', () async {
    teams.rosters = {..._rosters, _team(4): _rosters[_team(4)]!.sublist(1)};

    expect(await code(_p(1)), 'friend_duel.sheet_inconsistent');
  });

  test('a failed read of the champion passes through', () async {
    finishRoom();
    sheets.sheet = _sheet(locked: 4, settled: 4);
    teams.failChampion = const AppError.transient('db.down', 'down');

    expect(await code(_p(1)), 'db.down');
  });
}
