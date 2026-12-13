import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/index.dart' as page_route;
import 'competition_route_harness.dart';

// NKtmd09d4
const _duelId = '33333333-3333-3333-3333-333333333333';

/// Player [n] of 1 .. 24. Player 1 is the group member who reads the page;
/// team `t` holds the six from `(t - 1) * 6 + 1`.
String _player(int n) => n == 1
    ? kMemberUserId
    : 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuelTeamId _team(int t) =>
    FriendDuelTeamId('eeeeeeee-0000-0000-0000-00000000000$t');

int _teamOfPlayer(int n) => (n - 1) ~/ 6 + 1;

/// The `t` of a team made by [_team].
int _teamNumber(FriendDuelTeamId id) =>
    int.parse(id.value.substring(id.value.length - 1));

final _rosters = <FriendDuelTeamId, List<UserId>>{
  for (var t = 1; t <= 4; t++)
    _team(t): [for (var i = 1; i <= 6; i++) UserId(_player((t - 1) * 6 + i))],
};

final _teamList = <FriendDuelTeam>[
  for (var t = 1; t <= 4; t++)
    FriendDuelTeam.fromStored(
      id: _team(t),
      duelId: const FriendDuelId(_duelId),
      leaderId: UserId(_player((t - 1) * 6 + 1)),
      name: 'Team $t',
      slot: t - 1,
      createdAt: DateTime.utc(2026, 12, 2),
    ),
];

/// Four teams of six, approved; [finished] moves it through the final.
FriendDuel _room({bool finished = false}) {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(kGroupId),
    creatorId: const UserId(kMemberUserId),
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
  final running = (approved as Ok<FriendDuel>).value;
  if (!finished) {
    return running;
  }
  final inFinal = running.startFinal();
  final done = (inFinal as Ok<FriendDuel>).value.finish();
  return (done as Ok<FriendDuel>).value;
}

DateTime _kickoff(int round) => DateTime.utc(2026, 12, 5 + round, 18);

/// Rounds 1 .. 3 of the round-robin and the final (4). [locked] rounds have
/// started and [settled] of them are in; every player of team `t` scores `t`
/// points in each locked round, so team `t` makes `6 * t`.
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
              userId: UserId(_player(i)),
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

/// The reads of an approved room the page makes.
final class _Store implements FriendDuelStore {
  _Store(this.room);

  final FriendDuel room;

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      Result.ok(<UserId>[for (var i = 1; i <= 24; i++) UserId(_player(i))]);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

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
  FriendDuelTeamId? champion;

  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok(_teamList);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(_rosters);

  @override
  Future<Result<FriendDuelTeamId?>> championTeamOf(FriendDuelId duelId) async =>
      Result.ok(champion);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

/// No player has a profile: a team's name on the wire cannot come from here.
final class _Profiles implements WeeklyLeagueProfileReader {
  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async => const Result.ok(<UserId, WeeklyLeagueMemberProfile>{});
}

Map<String, Object?> _map(Object? raw) => raw! as Map<String, Object?>;

List<Map<String, Object?>> _maps(Object? raw) => <Map<String, Object?>>[
  for (final Object? item in raw! as List<Object?>) _map(item),
];

/// GET `/groups/{id}/duels/{duelId}` over an approved team room of four
/// teams of six, through the real `GetFriendDuel` and the wire mapper.
void main() {
  late InMemoryGroupRepository groups;
  late _Sheets sheets;
  late _Teams teams;

  setUp(() {
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      )
      ..seedMembership(
        storedMembership(
          id: kOwnerMembershipId,
          userId: kOwnerUserId,
          role: GroupRole.owner,
        ),
      );
    sheets = _Sheets();
    teams = _Teams();
  });

  Future<Map<String, Object?>> readPage({
    required DateTime now,
    FriendDuel? room,
    AuthenticatedUser? principal,
  }) async {
    final root = CompositionRoot.forTesting(
      getFriendDuel: GetFriendDuel(
        store: _Store(room ?? _room()),
        teams: teams,
        sheets: sheets,
        groups: groups,
        profiles: _Profiles(),
        clock: FixedClock(now),
      ),
    );
    final response = await page_route.onRequest(
      wireContext(
        root: root,
        principal: principal ?? memberPrincipal(),
        method: HttpMethod.get,
      ),
      kGroupId,
      _duelId,
    );
    expect(response.statusCode, HttpStatus.ok);
    return decodeBody(response);
  }

  test('before the first kickoff the opponent team is secret', () async {
    sheets.sheet = _sheet(locked: 1, settled: 0);

    final page = await readPage(
      now: _kickoff(1).subtract(const Duration(hours: 1)),
    );

    final standings = _maps(page['standings']);
    expect(standings, hasLength(4));
    expect(
      <Object?>{for (final s in standings) s['user_id']},
      <Object?>{for (var t = 1; t <= 4; t++) _team(t).value},
    );
    for (final line in standings) {
      final t = _teamNumber(FriendDuelTeamId(line['user_id']! as String));
      expect(line['display_name'], 'Team $t');
      expect(line['avatar_url'], isNull);
      expect(line['league_points'], 0);
      expect(line['is_me'], t == 1);
    }

    final rounds = _maps(page['rounds']);
    expect(rounds.map((r) => r['round']), [1, 2, 3]);
    final first = rounds.first;
    expect(first['status'], 'live');
    expect(first['opponent_hidden'], isTrue);
    expect(first['opponent_user_id'], isNull);
    expect(first['opponent_name'], isNull);
    expect(first['opponent_points'], isNull);
    expect(first['result'], isNull);
    expect(first['my_points'], 6);
    expect(first['reveals_at'], _kickoff(1).toIso8601String());
    for (final later in rounds.skip(1)) {
      expect(later['status'], 'upcoming');
      expect(later['opponent_hidden'], isTrue);
      expect(later['my_points'], isNull);
    }

    final duel = _map(page['duel']);
    expect(duel['mode'], 'teams');
    expect(duel.containsKey('champion_team_id'), isFalse);
    expect(page.containsKey('final'), isFalse);
  });

  test('after the first kickoff the opponent is named by team', () async {
    sheets.sheet = _sheet(locked: 1, settled: 0);
    final opponent = _opponentOf(1, 1);
    final k = _teamNumber(opponent);

    final page = await readPage(now: _kickoff(1).add(const Duration(hours: 1)));

    final first = _maps(page['rounds']).first;
    expect(first['opponent_hidden'], isFalse);
    expect(first['opponent_user_id'], opponent.value);
    expect(first['opponent_name'], 'Team $k');
    expect(first['opponent_avatar_url'], isNull);
    expect(first['my_points'], 6);
    expect(first['opponent_points'], 6 * k);
    expect(first['result'], H2hMatchResult.loss.wireName);
    expect(first['opponent_absent'], isFalse);
  });

  test('settled rounds fill the table and name the finalists', () async {
    sheets.sheet = _sheet(locked: 3, settled: 3);

    final page = await readPage(now: _kickoff(3).add(const Duration(days: 1)));

    final standings = _maps(page['standings']);
    expect(standings.map((s) => s['rank']), [1, 2, 3, 4]);
    expect(standings.map((s) => s['user_id']), [
      for (final t in [4, 3, 2, 1]) _team(t).value,
    ]);
    expect(standings.map((s) => s['display_name']), [
      'Team 4',
      'Team 3',
      'Team 2',
      'Team 1',
    ]);
    expect(standings.map((s) => s['played']), [3, 3, 3, 3]);
    expect(standings.map((s) => s['won']), [3, 2, 1, 0]);
    expect(standings.map((s) => s['lost']), [0, 1, 2, 3]);
    expect(standings.map((s) => s['league_points']), [9, 6, 3, 0]);
    expect(standings.map((s) => s['points_for']), [72, 54, 36, 18]);
    expect(standings.map((s) => s['is_me']), [false, false, false, true]);
    expect(standings.first['form'], ['win', 'win', 'win']);
    expect(standings.last['form'], ['loss', 'loss', 'loss']);

    final rounds = _maps(page['rounds']);
    expect(rounds, hasLength(3));
    for (final round in rounds) {
      final number = round['round']! as int;
      final opponent = _opponentOf(1, number);
      expect(round['status'], 'settled');
      expect(round['opponent_hidden'], isFalse);
      expect(round['opponent_user_id'], opponent.value);
      expect(round['opponent_name'], 'Team ${_teamNumber(opponent)}');
      expect(round['my_points'], 6);
      expect(round['opponent_points'], 6 * _teamNumber(opponent));
      expect(round['result'], H2hMatchResult.loss.wireName);
    }

    final decider = _map(page['final']);
    expect(decider['first_user_id'], _team(4).value);
    expect(decider['first_name'], 'Team 4');
    expect(decider['second_user_id'], _team(3).value);
    expect(decider['second_name'], 'Team 3');
    expect(decider.containsKey('winner_user_id'), isFalse);
    expect(decider.containsKey('outcome'), isFalse);
  });

  test('a finished room names its stored champion team', () async {
    sheets.sheet = _sheet(locked: 4, settled: 4);
    // The stored champion is not the final's decision as read now: a result
    // corrected after the crowning changes the decision, never the champion.
    teams.champion = _team(4);

    final page = await readPage(
      now: _kickoff(4).add(const Duration(days: 1)),
      room: _room(finished: true),
    );

    final duel = _map(page['duel']);
    expect(duel['status'], 'finished');
    expect(duel['champion_team_id'], _team(4).value);
    expect(duel['champion_team_name'], 'Team 4');
    expect(duel.containsKey('champion_user_id'), isFalse);
    expect(duel.containsKey('champion_name'), isFalse);

    final decider = _map(page['final']);
    expect(decider['first_user_id'], _team(4).value);
    expect(decider['second_user_id'], _team(3).value);
    expect(decider['winner_user_id'], _team(3).value);
    expect(decider['outcome'], 'points');
  });

  test('a group member who plays in no team reads the table only', () async {
    sheets.sheet = _sheet(locked: 3, settled: 3);

    final page = await readPage(
      now: _kickoff(3).add(const Duration(days: 1)),
      principal: ownerPrincipal(),
    );

    expect(_map(page['duel'])['is_member'], isFalse);
    expect(page['rounds'], isEmpty);
    final standings = _maps(page['standings']);
    expect(standings, hasLength(4));
    expect(standings.every((s) => s['is_me'] == false), isTrue);
    expect(standings.first['user_id'], _team(4).value);
    expect(_map(page['final'])['first_name'], 'Team 4');
  });
}
