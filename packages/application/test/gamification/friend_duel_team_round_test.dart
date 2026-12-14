import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtmd09d6b
// NKtlg11b4
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _groupOnly = 'dddddddd-0000-0000-0000-000000000001';

/// Player [n] of 1 .. 24; team `t` holds the six from `(t - 1) * 6 + 1`.
String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuelTeamId _team(int t) =>
    FriendDuelTeamId('eeeeeeee-0000-0000-0000-00000000000$t');

List<UserId> _playersOfTeam(int t) => [
  for (var i = 1; i <= 6; i++) UserId(_p((t - 1) * 6 + i)),
];

final _rosters = <FriendDuelTeamId, List<UserId>>{
  for (var t = 1; t <= 4; t++) _team(t): _playersOfTeam(t),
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

FriendDuel _room({FriendDuelMode mode = FriendDuelMode.teams}) {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_p(1)),
    name: 'Cup',
    size: mode == FriendDuelMode.teams ? 24 : 10,
    createdAt: DateTime.utc(2026, 12, 1),
    mode: mode,
    teamSize: mode == FriendDuelMode.teams ? 6 : null,
  );
  return (created as Ok<FriendDuel>).value;
}

FriendDuel _running() {
  final full = _room().markFull();
  final approved = (full as Ok<FriendDuel>).value.approve(
    by: const UserId('00000000-0000-4000-8341-0000000000aa'),
    at: DateTime.utc(2026, 12, 5),
  );
  return (approved as Ok<FriendDuel>).value;
}

DateTime _kickoff(int round) => DateTime.utc(2026, 12, 5 + round, 18);

/// Rounds 1 .. 3 of the round-robin and the final (4). Every player of team
/// `t` scores `t` points in each locked round.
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
              points: (i - 1) ~/ 6 + 1,
              exactCount: 0,
              predictedCount: 1,
            ),
      ],
      turns: const <int>[1, 2, 3],
      firstKickoffs: {for (var n = 1; n <= locked; n++) n: _kickoff(n)},
      fixtureCounts: {for (var n = 1; n <= 4; n++) n: 2},
    );

final class _Sheets implements FriendDuelSheetReader {
  FriendDuelSheet sheet = _sheet(locked: 1, settled: 0);

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async => const Result.ok(<FriendDuelFinalist>[]);
}

final class _Teams implements FriendDuelTeamStore {
  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(_teamList);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(_rosters);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

FriendDuelTie _tie({
  required int stage,
  required int place,
  required int first,
  required int second,
  required List<int> rounds,
}) => FriendDuelTie(
  id: FriendDuelTieId('99999999-0000-0000-0000-0000000000$stage$place'),
  stage: stage,
  place: place,
  firstTeamId: _team(first),
  secondTeamId: _team(second),
  winnerTeamId: null,
  legs: [
    for (final (index, round) in rounds.indexed)
      FriendDuelTieLeg(
        legNo: index + 1,
        roundNo: round,
        hostTeamId: _team(first),
      ),
  ],
);

/// Semi-finals in rounds 1 and 2: team 1 against team 2, team 3 against 4.
final class _Ties implements FriendDuelTieStore {
  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async =>
      Result.ok([
        _tie(stage: 1, place: 0, first: 1, second: 2, rounds: [1, 2]),
        _tie(stage: 1, place: 1, first: 3, second: 4, rounds: [1, 2]),
      ]);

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

const H2hFixturePick _pick = H2hFixturePick(
  homeGoals: 2,
  awayGoals: 1,
  isDouble: false,
  points: null,
  exact: false,
);

/// Hands back a pick of EVERY player on every fixture, whoever was asked and
/// whatever the clock, so a test proves the use-case withholds on its own.
final class _Picks implements FriendDuelPickReader {
  List<DateTime?> kickoffs = const <DateTime?>[];
  AppError? failWith;
  int reads = 0;
  List<UserId> lastOthers = const <UserId>[];

  @override
  Future<Result<List<H2hRoundFixture>>> fixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required UserId? opponent,
    required DateTime nowUtc,
  }) => throw StateError('a team room never reads one opponent');

  @override
  Future<Result<List<FriendDuelTeamFixture>>> teamFixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required List<UserId> others,
    required DateTime nowUtc,
  }) async {
    reads++;
    lastOthers = others;
    final failure = failWith;
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok([
      for (final (index, kickoff) in kickoffs.indexed)
        FriendDuelTeamFixture(
          fixtureId: 'f$index',
          homeTeam: 'Home',
          awayTeam: 'Away',
          homeTeamId: null,
          awayTeamId: null,
          kickoffAt: kickoff,
          counted: true,
          homeGoals: null,
          awayGoals: null,
          mine: _pick,
          others: {for (var i = 1; i <= 24; i++) UserId(_p(i)): _pick},
        ),
    ]);
  }
}

void main() {
  late InMemoryFriendDuelStore store;
  late InMemoryGroupRepository groups;
  late _Sheets sheets;
  late _Picks picks;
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
    picks = _Picks();
    now = _kickoff(1);
    picks.kickoffs = [now, now.add(const Duration(minutes: 1)), null];
  });

  Future<Result<FriendDuelTeamRoundPicks>> read(String userId, int round) {
    final clock = FakeClock(now);
    return GetFriendDuelRound(
      room: GetFriendDuel(
        store: store,
        teams: _Teams(),
        ties: _Ties(),
        sheets: sheets,
        groups: groups,
        profiles: _Profiles(),
        clock: clock,
      ),
      picks: picks,
      clock: clock,
    ).callTeam(
      principal: principalUser(userId: userId),
      duelId: _duelId,
      round: round,
    );
  }

  Future<FriendDuelTeamRoundPicks> ok(String userId, int round) async =>
      (await read(userId, round) as Ok<FriendDuelTeamRoundPicks>).value;

  Future<String> code(String userId, int round) async =>
      (await read(userId, round) as Err<FriendDuelTeamRoundPicks>).error.code;

  test('an individual room is not read as a team room', () async {
    store.rooms[0] = _room(mode: FriendDuelMode.individual);
    store.players[_duelId] = <String>[_p(1), _p(2)];

    expect(await code(_p(1), 1), 'friend_duel.not_team_room');
    expect(picks.reads, 0);
  });

  test('a member who holds no seat reads no round', () async {
    expect(await code(_groupOnly, 1), 'friend_duel.not_a_player');
    expect(picks.reads, 0);
  });

  test('a round below 1 is refused', () async {
    expect(await code(_p(1), 0), 'friend_duel.round_invalid');
    expect(picks.reads, 0);
  });

  test('a round the ties of the team do not hold is not found', () async {
    expect(await code(_p(1), 5), 'friend_duel.round_not_found');
    expect(picks.reads, 0);
  });

  test('a room not approved yet has no round', () async {
    store.rooms[0] = _room();

    expect(await code(_p(1), 1), 'friend_duel.round_not_found');
    expect(picks.reads, 0);
  });

  test(
    'before the first kickoff the draw is named, no pick is shown',
    () async {
      now = _kickoff(1).subtract(const Duration(hours: 1));
      picks.kickoffs = [_kickoff(1)];

      final round = await ok(_p(1), 1);

      expect(round.opponentHidden, isFalse);
      expect(round.opponentTeamId, _team(2));
      expect(round.opponents, _playersOfTeam(2));
      expect(round.teammates, _playersOfTeam(1).sublist(1));
      final line = round.fixtures.single;
      expect(line.mine, _pick);
      expect(line.picks, isEmpty);
      expect(line.picksHidden, isTrue);
    },
  );

  test('the others are shown per fixture, once it kicked off', () async {
    final round = await ok(_p(7), 1);

    final facing = _team(1);
    final asked = <UserId>[
      for (final player in _playersOfTeam(2))
        if (player != UserId(_p(7))) player,
      ..._rosters[facing]!,
    ];
    expect(round.teamId, _team(2));
    expect(round.opponentTeamId, facing);
    expect(round.opponents, _rosters[facing]);
    expect(picks.lastOthers, asked);
    final [started, ahead, unknown] = round.fixtures;
    expect(started.state, H2hFixtureState.live);
    expect(started.picks.keys.toSet(), asked.toSet());
    expect(started.picksHidden, isFalse);
    for (final line in [ahead, unknown]) {
      expect(line.mine, _pick);
      expect(line.picks, isEmpty);
      expect(line.picksHidden, isTrue);
    }
    expect(round.profiles[UserId(_p(8))]!.displayName, 'name ${_p(8)}');
    expect(round.teams, hasLength(4));
  });

  test('each team reads the legs of its own tie', () async {
    final round = await ok(_p(19), 2);

    expect(round.teamId, _team(4));
    expect(round.opponentTeamId, _team(3));
    expect(round.opponents, _playersOfTeam(3));
    expect(picks.lastOthers, hasLength(11));
  });

  test('a failing reader is returned as it is', () async {
    picks.failWith = const AppError.transient('db.down', 'down');

    expect(await code(_p(1), 1), 'db.down');
  });

  // NKtmd09d6c
  GetFriendDuelRound useCase() {
    final clock = FakeClock(now);
    return GetFriendDuelRound(
      room: GetFriendDuel(
        store: store,
        teams: _Teams(),
        ties: _Ties(),
        sheets: sheets,
        groups: groups,
        profiles: _Profiles(),
        clock: clock,
      ),
      picks: picks,
      clock: clock,
    );
  }

  test('callAny reads a team room as callTeam does', () async {
    final read = await useCase().callAny(
      principal: principalUser(userId: _p(7)),
      duelId: _duelId,
      round: 1,
    );

    final found = (read as Ok<FriendDuelAnyRound>).value;
    expect(found, isA<FriendDuelTeamsRound>());
    final round = (found as FriendDuelTeamsRound).picks;
    expect(round.teamId, _team(2));
    expect(round.opponentTeamId, _team(1));
    expect(round.fixtures, hasLength(3));
    expect(picks.reads, 1);
  });

  test('callAny sends an individual room down the individual path', () async {
    store.rooms[0] = _room(mode: FriendDuelMode.individual);
    store.players[_duelId] = <String>[_p(1), _p(2)];

    final read = await useCase().callAny(
      principal: principalUser(userId: _p(1)),
      duelId: _duelId,
      round: 0,
    );

    expect(
      (read as Err<FriendDuelAnyRound>).error.code,
      'friend_duel.round_invalid',
    );
    expect(picks.reads, 0);
  });

  test('callAny refuses what the room refuses', () async {
    final read = await useCase().callAny(
      principal: principalUser(userId: _groupOnly),
      duelId: _duelId,
      round: 1,
    );

    expect(
      (read as Err<FriendDuelAnyRound>).error.code,
      'friend_duel.not_a_player',
    );
    expect(picks.reads, 0);
  });
}
