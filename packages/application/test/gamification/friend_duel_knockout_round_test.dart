import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

// NKtlg11b2
const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';

/// Player [n] of 1 .. 24; team `t` holds the six from `(t - 1) * 6 + 1`.
String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuelTeamId _team(int t) =>
    FriendDuelTeamId('eeeeeeee-0000-0000-0000-00000000000$t');

List<UserId> _playersOfTeam(int t) => [
  for (var i = 1; i <= 6; i++) UserId(_p((t - 1) * 6 + i)),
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

DateTime _kickoff(int round) => DateTime.utc(2026, 12, 5 + round, 18);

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
  legs: [
    for (final (index, round) in rounds.indexed)
      FriendDuelTieLeg(
        legNo: index + 1,
        roundNo: round,
        hostTeamId: _team(first),
      ),
  ],
);

/// Five rounds, the first [locked] of them started and settled.
final class _Sheets implements FriendDuelSheetReader {
  int locked = 5;

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async => Result.ok(
    FriendDuelSheet(
      members: const <H2hMember>[],
      rounds: [
        for (var n = 1; n <= 5; n++)
          H2hRoundRef(number: n, day: DateTime.utc(2026, 12, 5 + n)),
      ],
      lockedRounds: {for (var n = 1; n <= locked; n++) n},
      settledRounds: {for (var n = 1; n <= locked; n++) n},
      scores: const <H2hRoundScore>[],
      turns: const <int>[1, 2, 3],
      firstKickoffs: {for (var n = 1; n <= locked; n++) n: _kickoff(n)},
      fixtureCounts: {for (var n = 1; n <= 5; n++) n: 1},
    ),
  );

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) => throw StateError('a knockout has no round-robin final');
}

/// Semi-finals in rounds 1 and 2, the final (teams 2 and 4) in 4 and 5.
final class _Ties implements FriendDuelTieStore {
  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async =>
      Result.ok([
        _tie(stage: 1, place: 0, first: 1, second: 2, rounds: [1, 2]),
        _tie(stage: 1, place: 1, first: 3, second: 4, rounds: [1, 2]),
        _tie(stage: 2, place: 0, first: 2, second: 4, rounds: [4, 5]),
      ]);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Teams implements FriendDuelTeamStore {
  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok([
        for (var t = 1; t <= 4; t++)
          FriendDuelTeam.fromStored(
            id: _team(t),
            duelId: const FriendDuelId(_duelId),
            leaderId: UserId(_p((t - 1) * 6 + 1)),
            name: 'Team $t',
            slot: t - 1,
            createdAt: DateTime.utc(2026, 12, 2),
          ),
      ]);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async =>
      Result.ok({for (var t = 1; t <= 4; t++) _team(t): _playersOfTeam(t)});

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

/// One fixture per round, with a pick of every player whoever was asked.
final class _Picks implements FriendDuelPickReader {
  DateTime kickoff = _kickoff(5);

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
  }) async => Result.ok([
    FriendDuelTeamFixture(
      fixtureId: 'f$round',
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

void main() {
  late InMemoryFriendDuelStore store;
  late _Sheets sheets;
  late _Picks picks;

  setUp(() {
    store = InMemoryFriendDuelStore()..rooms.add(_running());
    store.players[_duelId] = <String>[for (var i = 1; i <= 24; i++) _p(i)];
    sheets = _Sheets();
    picks = _Picks();
  });

  Future<Result<FriendDuelTeamRoundPicks>> read(int player, int round) {
    final clock = FakeClock(_kickoff(5));
    return GetFriendDuelRound(
      room: GetFriendDuel(
        store: store,
        teams: _Teams(),
        ties: _Ties(),
        sheets: sheets,
        groups: InMemoryGroupRepository(),
        profiles: _Profiles(),
        clock: clock,
      ),
      picks: picks,
      clock: clock,
    ).callTeam(
      principal: principalUser(userId: _p(player)),
      duelId: _duelId,
      round: round,
    );
  }

  Future<String> code(int player, int round) async =>
      (await read(player, round) as Err<FriendDuelTeamRoundPicks>).error.code;

  test('a leg past the number of teams is read against its tie', () async {
    final round = (await read(7, 5) as Ok<FriendDuelTeamRoundPicks>).value;

    expect(round.teamId, _team(2));
    expect(round.opponentTeamId, _team(4));
    expect(round.opponents, _playersOfTeam(4));
    expect(round.opponentHidden, isFalse);
    expect(round.fixtures.single.picks, hasLength(11));
  });

  test('a leg not started names the opponent and hides picks', () async {
    sheets.locked = 3;
    picks.kickoff = _kickoff(5).add(const Duration(hours: 1));

    final round = (await read(7, 4) as Ok<FriendDuelTeamRoundPicks>).value;

    expect(round.status, FriendDuelRoundStatus.upcoming);
    expect(round.opponentTeamId, _team(4));
    expect(round.fixtures.single.picks, isEmpty);
    expect(round.fixtures.single.picksHidden, isTrue);
  });

  test('a team reads only the legs of its own ties', () async {
    expect(await code(1, 4), 'friend_duel.round_not_found');
    expect(await code(7, 9), 'friend_duel.round_not_found');
    expect(await code(7, 0), 'friend_duel.round_invalid');
  });
}
