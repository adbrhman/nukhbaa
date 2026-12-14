import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/groups/[id]/duels/[duelId]/rounds/[n].dart' as route;
import 'competition_route_harness.dart';

// NKtlg11b4b2
const _duelId = '33333333-3333-3333-3333-333333333333';
const _otherGroupId = '77777777-7777-7777-7777-777777777777';

/// Player [n] of 1 .. 24; team `t` holds the six from `(t - 1) * 6 + 1`.
String _player(int n) =>
    'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

AuthenticatedUser _principal(int n) =>
    AuthenticatedUser(userId: UserId(_player(n)), role: PlatformRole.user);

FriendDuelTeamId _team(int t) =>
    FriendDuelTeamId('eeeeeeee-0000-0000-0000-00000000000$t');

List<UserId> _playersOfTeam(int t) => [
  for (var i = 1; i <= 6; i++) UserId(_player((t - 1) * 6 + i)),
];

final _rosters = <FriendDuelTeamId, List<UserId>>{
  for (var t = 1; t <= 4; t++) _team(t): _playersOfTeam(t),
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

/// Four teams of six, approved.
FriendDuel _running() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(kGroupId),
    creatorId: UserId(_player(1)),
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

/// Five rounds, the first [locked] of them started and settled.
FriendDuelSheet _sheet({required int locked}) => FriendDuelSheet(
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
  fixtureCounts: {for (var n = 1; n <= 5; n++) n: 3},
);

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

/// The reads of an approved room the page and the rounds make.
final class _Store implements FriendDuelStore {
  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(_running());

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      Result.ok(<UserId>[for (var i = 1; i <= 24; i++) UserId(_player(i))]);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Sheets implements FriendDuelSheetReader {
  FriendDuelSheet sheet = _sheet(locked: 1);

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) => throw StateError('a knockout has no round-robin final');
}

/// Semi-finals in rounds 1 and 2, the final (teams 2 and 4) in 4 and 5.
final class _Ties implements FriendDuelTieStore {
  AppError? failWith;

  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async {
    final failure = failWith;
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok([
      _tie(stage: 1, place: 0, first: 1, second: 2, rounds: [1, 2]),
      _tie(stage: 1, place: 1, first: 3, second: 4, rounds: [1, 2]),
      _tie(stage: 2, place: 0, first: 2, second: 4, rounds: [4, 5]),
    ]);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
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
/// whatever the clock, so the route test proves what leaves the use-case.
final class _Picks implements FriendDuelPickReader {
  List<DateTime?> kickoffs = const <DateTime?>[];
  AppError? failure;
  int reads = 0;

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
    final error = failure;
    if (error != null) {
      return Result.err(error);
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
          others: {for (var i = 1; i <= 24; i++) UserId(_player(i)): _pick},
        ),
    ]);
  }
}

/// GET `/groups/{id}/duels/{duelId}/rounds/{n}` over an approved team room of
/// four teams of six, read from its knockout ties, through the real
/// use-cases and the wire mapper.
void main() {
  late InMemoryGroupRepository groups;
  late _Sheets sheets;
  late _Ties ties;
  late _Picks picks;
  late DateTime now;

  setUp(() {
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
    sheets = _Sheets();
    ties = _Ties();
    picks = _Picks();
    now = _kickoff(1);
    picks.kickoffs = [now, now.add(const Duration(minutes: 1)), null];
  });

  Future<Response> read({
    required AuthenticatedUser principal,
    String round = '1',
    String groupId = kGroupId,
  }) {
    final clock = FixedClock(now);
    final root = CompositionRoot.forTesting(
      getFriendDuelRound: GetFriendDuelRound(
        room: GetFriendDuel(
          store: _Store(),
          teams: _Teams(),
          ties: ties,
          sheets: sheets,
          groups: groups,
          profiles: _Profiles(),
          clock: clock,
        ),
        picks: picks,
        clock: clock,
      ),
    );
    return route.onRequest(
      wireContext(root: root, principal: principal, method: HttpMethod.get),
      groupId,
      _duelId,
      round,
    );
  }

  Future<FriendDuelTeamRoundDto> dtoOf(Response response) async {
    expect(response.statusCode, HttpStatus.ok);
    return FriendDuelTeamRoundDto.fromJson(await decodeBody(response));
  }

  Future<void> expectRefusal(Response response, int status, String code) async {
    expect(response.statusCode, status);
    expect((await decodeBody(response))['code'], code);
  }

  test('a leg not started names the opponent and hides the picks', () async {
    sheets.sheet = _sheet(locked: 0);
    now = _kickoff(1).subtract(const Duration(hours: 1));
    picks.kickoffs = [_kickoff(1)];

    final response = await read(principal: _principal(1));

    final dto = await dtoOf(response);
    expect(dto.round, 1);
    expect(dto.teamId, _team(1).value);
    expect(dto.opponentHidden, isFalse);
    expect(dto.opponentTeamId, _team(2).value);
    expect(dto.opponentIds, [
      for (final player in _playersOfTeam(2)) player.value,
    ]);
    expect(dto.teammateIds, [
      for (final player in _playersOfTeam(1).sublist(1)) player.value,
    ]);
    final line = dto.fixtures.single;
    expect(line.mine?.homeGoals, 2);
    expect(line.picks, isEmpty);
    expect(line.picksHidden, isTrue);
  });

  test('after a kickoff the picks of both teams are sent, by player', () async {
    final response = await read(principal: _principal(7));

    final dto = await dtoOf(response);
    expect(dto.teamId, _team(2).value);
    expect(dto.opponentHidden, isFalse);
    expect(dto.opponentTeamId, _team(1).value);
    final mates = [
      for (final player in _playersOfTeam(2))
        if (player != UserId(_player(7))) player.value,
    ];
    final rivals = [for (final player in _playersOfTeam(1)) player.value];
    expect(dto.teammateIds, mates);
    expect(dto.opponentIds, rivals);

    final [started, ahead, unknown] = dto.fixtures;
    expect(started.picksHidden, isFalse);
    expect(started.picks.map((p) => p.userId), [...mates, ...rivals]);
    expect(started.picks.map((p) => p.userId), isNot(contains(_player(7))));
    for (final line in started.picks) {
      expect(line.pick.homeGoals, 2);
      expect(line.pick.awayGoals, 1);
    }
    for (final line in [ahead, unknown]) {
      expect(line.mine, isNotNull);
      expect(line.picks, isEmpty);
      expect(line.picksHidden, isTrue);
    }
  });

  test('the wire has the documented keys and no opponent pick field', () async {
    final response = await read(principal: _principal(7));

    final body = await decodeBody(response);
    expect(body.keys.toSet(), {
      'schema_version',
      'round',
      'status',
      'team_id',
      'opponent_team_id',
      'opponent_hidden',
      'teammate_ids',
      'opponent_ids',
      'fixtures',
    });
    final fixture =
        (body['fixtures']! as List<Object?>).first! as Map<String, Object?>;
    expect(fixture.containsKey('theirs'), isFalse);
    expect(fixture.containsKey('picks'), isTrue);
    expect(fixture.containsKey('picks_hidden'), isTrue);
  });

  test('a leg of the final is read against the other finalist', () async {
    sheets.sheet = _sheet(locked: 5);
    now = _kickoff(5);

    final dto = await dtoOf(await read(principal: _principal(19), round: '5'));

    expect(dto.round, 5);
    expect(dto.teamId, _team(4).value);
    expect(dto.opponentTeamId, _team(2).value);
    expect(dto.opponentIds, [
      for (final player in _playersOfTeam(2)) player.value,
    ]);
  });

  test('a team reads only the legs of its own ties', () async {
    sheets.sheet = _sheet(locked: 5);
    now = _kickoff(5);

    await expectRefusal(
      await read(principal: _principal(1), round: '4'),
      HttpStatus.conflict,
      'friend_duel.round_not_found',
    );
    await expectRefusal(
      await read(principal: _principal(1), round: '3'),
      HttpStatus.conflict,
      'friend_duel.round_not_found',
    );
    await expectRefusal(
      await read(principal: _principal(19), round: '9'),
      HttpStatus.conflict,
      'friend_duel.round_not_found',
    );
    expect(picks.reads, 0);
  });

  test('a member who holds no seat reads no round', () async {
    await expectRefusal(
      await read(principal: memberPrincipal()),
      HttpStatus.unauthorized,
      'friend_duel.not_a_player',
    );
    expect(picks.reads, 0);
  });

  test('a round that is not a number from 1 is a bad request', () async {
    for (final round in ['0', '-1', 'x']) {
      await expectRefusal(
        await read(principal: _principal(1), round: round),
        HttpStatus.badRequest,
        'friend_duel.round_invalid',
      );
    }
    expect(picks.reads, 0);
  });

  test('the room of another group in the path is not found', () async {
    await expectRefusal(
      await read(principal: _principal(1), groupId: _otherGroupId),
      HttpStatus.conflict,
      'friend_duel.not_found',
    );
  });

  test('a failed pick read is answered as it is', () async {
    picks.failure = const AppError.transient('db.down', 'down');

    await expectRefusal(
      await read(principal: _principal(1)),
      HttpStatus.serviceUnavailable,
      'db.down',
    );
  });

  test('a failed tie read is answered as it is', () async {
    ties.failWith = const AppError.transient('db.down', 'down');

    await expectRefusal(
      await read(principal: _principal(1)),
      HttpStatus.serviceUnavailable,
      'db.down',
    );
    expect(picks.reads, 0);
  });
}
