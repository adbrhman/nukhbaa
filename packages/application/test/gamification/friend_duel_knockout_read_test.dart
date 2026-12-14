import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtlg11b1
// NKtlg11b4
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';

/// Player [n] of 1 .. 24; team `t` holds the six from `(t - 1) * 6 + 1`.
String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuelTeamId _team(int t) =>
    FriendDuelTeamId('eeeeeeee-0000-0000-0000-00000000000$t');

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

/// Every player of team `t` scores `t` points in each locked round.
FriendDuelSheet _sheet({required int locked, required int settled}) =>
    FriendDuelSheet(
      members: const <H2hMember>[],
      rounds: [
        for (var n = 1; n <= 3; n++)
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
              points: (i - 1) ~/ 6 + 1,
              exactCount: 0,
              predictedCount: 1,
            ),
      ],
      turns: const <int>[1, 2, 3],
      firstKickoffs: {
        for (var n = 1; n <= locked; n++) n: DateTime.utc(2026, 12, 5 + n, 18),
      },
      fixtureCounts: {for (var n = 1; n <= 3; n++) n: 2},
    );

FriendDuelTie _tie({
  required int stage,
  required int place,
  required int first,
  required int second,
  required List<int> rounds,
  int? winner,
}) => FriendDuelTie(
  id: FriendDuelTieId('99999999-0000-0000-0000-0000000000$stage$place'),
  stage: stage,
  place: place,
  firstTeamId: _team(first),
  secondTeamId: _team(second),
  winnerTeamId: winner == null ? null : _team(winner),
  legs: [
    for (final (index, round) in rounds.indexed)
      FriendDuelTieLeg(
        legNo: index + 1,
        roundNo: round,
        hostTeamId: _team(first),
      ),
  ],
);

final class _Sheets implements FriendDuelSheetReader {
  FriendDuelSheet sheet = _sheet(locked: 2, settled: 1);

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) => throw StateError('a knockout has no round-robin final');
}

final class _Ties implements FriendDuelTieStore {
  List<FriendDuelTie> ties = <FriendDuelTie>[];
  AppError? failWith;

  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async {
    final failure = failWith;
    return failure != null ? Result.err(failure) : Result.ok(ties);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Teams implements FriendDuelTeamStore {
  Map<FriendDuelTeamId, List<UserId>> rosters = _rosters;
  FriendDuelTeamId? champion;
  AppError? failChampion;

  @override
  Future<Result<FriendDuelTeamId?>> championTeamOf(FriendDuelId duelId) async {
    final failure = failChampion;
    return failure != null ? Result.err(failure) : Result.ok(champion);
  }

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(_teamList);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(rosters);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Profiles implements WeeklyLeagueProfileReader {
  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async => Result.ok({
    for (final id in userIds)
      id: WeeklyLeagueMemberProfile(displayName: 'name ${id.value}'),
  });
}

void main() {
  late InMemoryFriendDuelStore store;
  late _Sheets sheets;
  late _Ties ties;
  late _Teams teams;

  setUp(() {
    store = InMemoryFriendDuelStore()..rooms.add(_running());
    store.players[_duelId] = <String>[for (var i = 1; i <= 24; i++) _p(i)];
    sheets = _Sheets();
    teams = _Teams();
    ties = _Ties()
      ..ties = [
        _tie(stage: 1, place: 0, first: 1, second: 2, rounds: [1, 2]),
        _tie(stage: 1, place: 1, first: 3, second: 4, rounds: [1, 2]),
      ];
  });

  Future<Result<FriendDuelReading>> read(int player) =>
      GetFriendDuel(
        store: store,
        teams: teams,
        ties: ties,
        sheets: sheets,
        groups: InMemoryGroupRepository(),
        profiles: _Profiles(),
        clock: FakeClock(DateTime.utc(2026, 12, 7)),
      ).call(
        principal: principalUser(userId: _p(player)),
        duelId: _duelId,
      );

  Future<FriendDuelReading> ok(int player) async =>
      (await read(player) as Ok<FriendDuelReading>).value;

  test('the rounds are the legs of the reader team, with no table', () async {
    final reading = await ok(1);

    expect(reading.knockout, isTrue);
    expect(reading.teamPlacings, isEmpty);
    expect(reading.teamFinal, isNull);
    final [done, live] = reading.teamRounds;
    expect(done.opponentId, _team(2));
    expect(done.status, FriendDuelRoundStatus.settled);
    expect(done.match!.points, 6);
    expect(done.match!.opponentPoints, 12);
    expect(done.match!.result, H2hMatchResult.loss);
    expect(live.status, FriendDuelRoundStatus.live);
    expect(live.opponentHidden, isFalse);
  });

  test('a leg not started names the opponent and has no match', () async {
    sheets.sheet = _sheet(locked: 0, settled: 0);

    final round = (await ok(19)).teamRounds.first;

    expect(round.opponentId, _team(3));
    expect(round.status, FriendDuelRoundStatus.upcoming);
    expect(round.match, isNull);
  });

  test(
    'the last stage is the final; a leg with no round is left out',
    () async {
      ties.ties = [
        ...ties.ties,
        _tie(
          stage: 2,
          place: 0,
          first: 2,
          second: 4,
          rounds: [3, 4],
          winner: 4,
        ),
      ];
      sheets.sheet = _sheet(locked: 3, settled: 3);

      final finalist = await ok(7);
      final out = await ok(1);

      expect(finalist.teamRounds.map((r) => r.round), [1, 2, 3]);
      expect(finalist.teamRounds.last.opponentId, _team(4));
      expect(out.teamRounds.map((r) => r.round), [1, 2]);
      expect(out.teamFinal!.first, _team(2));
      expect(out.teamFinal!.second, _team(4));
      expect(out.teamFinal!.winner, _team(4));
      expect(out.teamFinal!.status, FriendDuelRoundStatus.settled);
    },
  );

  test('a room not drawn yet has no round and no final', () async {
    ties.ties = <FriendDuelTie>[];

    final reading = await ok(1);

    expect(reading.teamRounds, isEmpty);
    expect(reading.teamFinal, isNull);
  });

  test('a failing tie store is returned as it is', () async {
    ties.failWith = const AppError.transient('db.down', 'down');

    final failed = await read(1);

    expect((failed as Err<FriendDuelReading>).error.code, 'db.down');
  });

  test('a team short of a player is refused', () async {
    teams.rosters = {..._rosters, _team(4): _rosters[_team(4)]!.sublist(1)};

    final failed = await read(1);

    expect(
      (failed as Err<FriendDuelReading>).error.code,
      'friend_duel.sheet_inconsistent',
    );
  });

  test('a team room without a tie store cannot be read', () async {
    final failed =
        await GetFriendDuel(
          store: store,
          teams: teams,
          sheets: sheets,
          groups: InMemoryGroupRepository(),
          profiles: _Profiles(),
          clock: FakeClock(DateTime.utc(2026, 12, 7)),
        ).call(
          principal: principalUser(userId: _p(1)),
          duelId: _duelId,
        );

    expect(
      (failed as Err<FriendDuelReading>).error.code,
      'friend_duel.teams_unavailable',
    );
  });

  group('a finished room', () {
    setUp(() {
      final inFinal = store.rooms.single.startFinal();
      final finished = (inFinal as Ok<FriendDuel>).value.finish();
      store.rooms[0] = (finished as Ok<FriendDuel>).value;
    });

    test('carries the stored champion team', () async {
      teams.champion = _team(2);

      final reading = await ok(1);

      expect(reading.championTeamId, _team(2));
    });

    test('passes a failed read of the champion through', () async {
      teams.failChampion = const AppError.transient('db.down', 'down');

      final failed = await read(1);

      expect((failed as Err<FriendDuelReading>).error.code, 'db.down');
    });
  });
}
