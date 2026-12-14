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

// NKtlg11b4b1
const _duelId = '33333333-3333-3333-3333-333333333333';

/// Player [n] of 1 .. 24. Player 1 is the group member who reads the page;
/// team `t` holds the six from `(t - 1) * 6 + 1`.
String _player(int n) => n == 1
    ? kMemberUserId
    : 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuelTeamId _team(int t) =>
    FriendDuelTeamId('eeeeeeee-0000-0000-0000-00000000000$t');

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

/// Rounds 1 .. 3. [locked] rounds have started and [settled] of them are in;
/// every player of team `t` scores `t` points in each locked round, so team
/// `t` makes `6 * t`.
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
              userId: UserId(_player(i)),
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
/// teams of six, read from its knockout ties, through the real `GetFriendDuel`
/// and the wire mapper.
void main() {
  late InMemoryGroupRepository groups;
  late _Sheets sheets;
  late _Ties ties;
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
    ties = _Ties()
      ..ties = [
        _tie(stage: 1, place: 0, first: 1, second: 2, rounds: [1, 2]),
        _tie(stage: 1, place: 1, first: 3, second: 4, rounds: [1, 2]),
      ];
  });

  Future<Response> call({
    required DateTime now,
    FriendDuel? room,
    AuthenticatedUser? principal,
  }) {
    final root = CompositionRoot.forTesting(
      getFriendDuel: GetFriendDuel(
        store: _Store(room ?? _room()),
        teams: teams,
        ties: ties,
        sheets: sheets,
        groups: groups,
        profiles: _Profiles(),
        clock: FixedClock(now),
      ),
    );
    return page_route.onRequest(
      wireContext(
        root: root,
        principal: principal ?? memberPrincipal(),
        method: HttpMethod.get,
      ),
      kGroupId,
      _duelId,
    );
  }

  Future<Map<String, Object?>> readPage({
    required DateTime now,
    FriendDuel? room,
    AuthenticatedUser? principal,
  }) async {
    final response = await call(now: now, room: room, principal: principal);
    expect(response.statusCode, HttpStatus.ok);
    return decodeBody(response);
  }

  void drawFinal() {
    ties.ties = [
      ...ties.ties,
      _tie(stage: 2, place: 0, first: 2, second: 4, rounds: [3, 4], winner: 4),
    ];
    sheets.sheet = _sheet(locked: 3, settled: 3);
  }

  test('the rounds are the legs of the reader team, with no table', () async {
    final page = await readPage(now: DateTime.utc(2026, 12, 7));

    expect(page['standings'], isEmpty);
    expect(page['final'], isNull);
    final duel = _map(page['duel']);
    expect(duel['mode'], 'teams');
    expect(duel['champion_team_id'], isNull);

    final [done, live] = _maps(page['rounds']);
    expect(done['round'], 1);
    expect(done['status'], 'settled');
    expect(done['opponent_hidden'], isFalse);
    expect(done['opponent_user_id'], _team(2).value);
    expect(done['opponent_name'], 'Team 2');
    expect(done['my_points'], 6);
    expect(done['opponent_points'], 12);
    expect(done['result'], H2hMatchResult.loss.wireName);
    expect(live['round'], 2);
    expect(live['status'], 'live');
    expect(live['opponent_hidden'], isFalse);
    expect(live['opponent_user_id'], _team(2).value);
    expect(live['opponent_name'], 'Team 2');
  });

  test('a leg not started names the opponent and has no result', () async {
    sheets.sheet = _sheet(locked: 0, settled: 0);

    final page = await readPage(now: DateTime.utc(2026, 12, 5));

    final first = _maps(page['rounds']).first;
    expect(first['round'], 1);
    expect(first['status'], 'upcoming');
    expect(first['opponent_hidden'], isFalse);
    expect(first['opponent_user_id'], _team(2).value);
    expect(first['opponent_name'], 'Team 2');
    expect(first['opponent_points'], isNull);
    expect(first['result'], isNull);
  });

  test('the last stage is the final, named by team', () async {
    drawFinal();

    final page = await readPage(now: DateTime.utc(2026, 12, 9));

    expect(_maps(page['rounds']).map((r) => r['round']), [1, 2]);
    final decider = _map(page['final']);
    expect(decider['first_user_id'], _team(2).value);
    expect(decider['first_name'], 'Team 2');
    expect(decider['second_user_id'], _team(4).value);
    expect(decider['second_name'], 'Team 4');
    expect(decider['winner_user_id'], _team(4).value);
    expect(decider['outcome'], isNull);
    expect(_map(page['duel'])['champion_team_id'], isNull);
  });

  test('a finished room names its stored champion team', () async {
    drawFinal();
    teams.champion = _team(2);

    final page = await readPage(
      now: DateTime.utc(2026, 12, 10),
      room: _room(finished: true),
    );

    final duel = _map(page['duel']);
    expect(duel['status'], 'finished');
    expect(duel['champion_team_id'], _team(2).value);
    expect(duel['champion_team_name'], 'Team 2');
    expect(duel['champion_user_id'], isNull);
    expect(duel['champion_name'], isNull);
  });

  test('a group member who plays in no team reads the final only', () async {
    drawFinal();

    final page = await readPage(
      now: DateTime.utc(2026, 12, 9),
      principal: ownerPrincipal(),
    );

    expect(_map(page['duel'])['is_member'], isFalse);
    expect(page['rounds'], isEmpty);
    expect(page['standings'], isEmpty);
    expect(_map(page['final'])['first_name'], 'Team 2');
  });

  test('a failing tie store is answered as it is', () async {
    ties.failWith = const AppError.transient('db.down', 'down');

    final response = await call(now: DateTime.utc(2026, 12, 7));

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect((await decodeBody(response))['code'], 'db.down');
  });
}
