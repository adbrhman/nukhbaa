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

const _duelId = '12121212-1212-1212-1212-121212121212';
const _otherGroupId = '77777777-7777-7777-7777-777777777777';

final _now = DateTime.utc(2026, 12, 13, 12);

/// Seat [n] of the room: 1 is its creator, 2 the member who reads.
String _player(int n) => switch (n) {
  1 => kOwnerUserId,
  2 => kMemberUserId,
  _ => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}',
};

/// Rounds `1 .. settled` are settled and the next [upcoming] are not started.
/// A player's points in a round are his seat number, so seats 10 and 9 meet
/// in the final. With [memberSeated] false somebody else holds seat 2.
FriendDuelSheet _sheet({
  required int settled,
  int upcoming = 0,
  bool memberSeated = true,
}) {
  String seat(int n) => n == 2 && !memberSeated ? _player(11) : _player(n);
  return FriendDuelSheet(
    members: [
      for (var i = 1; i <= 10; i++)
        H2hMember(
          userId: UserId(seat(i)),
          slot: i - 1,
          joinedAt: DateTime.utc(2026, 12, 1, i),
        ),
    ],
    rounds: [
      for (var n = 1; n <= settled + upcoming; n++)
        H2hRoundRef(number: n, day: DateTime.utc(2026, 12, 5 + n)),
    ],
    lockedRounds: {for (var n = 1; n <= settled; n++) n},
    settledRounds: {for (var n = 1; n <= settled; n++) n},
    scores: [
      for (var n = 1; n <= settled; n++)
        for (var i = 1; i <= 10; i++)
          H2hRoundScore(
            userId: UserId(seat(i)),
            round: n,
            points: i,
            exactCount: 0,
            predictedCount: 3,
          ),
    ],
  );
}

H2hRoundFixture _fixture(
  String id,
  DateTime kickoff, {
  int? homeGoals,
  int? awayGoals,
}) => H2hRoundFixture(
  fixtureId: id,
  homeTeam: 'Home',
  awayTeam: 'Away',
  homeTeamId: null,
  awayTeamId: null,
  kickoffAt: kickoff,
  counted: true,
  homeGoals: homeGoals,
  awayGoals: awayGoals,
  mine: const H2hFixturePick(
    homeGoals: 2,
    awayGoals: 1,
    isDouble: false,
    points: 3,
    exact: false,
  ),
  theirs: const H2hFixturePick(
    homeGoals: 0,
    awayGoals: 0,
    isDouble: true,
    points: null,
    exact: false,
  ),
);

/// Only the reads this route reaches.
final class _Store implements FriendDuelStore {
  FriendDuel? room;
  List<UserId> players = <UserId>[];

  @override
  Future<Result<FriendDuel?>> findById(FriendDuelId id) async =>
      Result.ok(room);

  @override
  Future<Result<List<UserId>>> playersOf(FriendDuelId id) async =>
      Result.ok(players);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Sheets implements FriendDuelSheetReader {
  FriendDuelSheet sheet = _sheet(settled: 2);

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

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
      id: const WeeklyLeagueMemberProfile(displayName: 'Player'),
  });
}

/// Hands back [fixtures] as they are, so the route test proves what leaves.
final class _Picks implements FriendDuelPickReader {
  List<H2hRoundFixture> fixtures = const <H2hRoundFixture>[];
  AppError? failure;
  int reads = 0;
  UserId? askedOpponent;

  @override
  Future<Result<List<H2hRoundFixture>>> fixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required UserId? opponent,
    required DateTime nowUtc,
  }) async {
    reads++;
    askedOpponent = opponent;
    final AppError? error = failure;
    return error != null ? Result.err(error) : Result.ok(fixtures);
  }

  // NKtmd09d6a
  @override
  Future<Result<List<FriendDuelTeamFixture>>> teamFixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required List<UserId> others,
    required DateTime nowUtc,
  }) => throw UnimplementedError('team picks are read from tmd09d6b on');
}

final class _Closed implements OwnerSwitches {
  const _Closed();

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(false);
}

FriendDuel _room() => FriendDuel.fromStored(
  id: (FriendDuelId.tryParse(_duelId) as Ok<FriendDuelId>).value,
  groupId: const GroupId(kGroupId),
  creatorId: const UserId(kOwnerUserId),
  name: 'Room',
  size: 10,
  status: FriendDuelStatus.running,
  approvedBy: const UserId(kOwnerUserId),
  approvedAt: DateTime.utc(2026, 12, 5),
  suspendedAt: null,
  deletedAt: null,
  createdAt: DateTime.utc(2026, 12, 2),
);

// NKfdl26b3c
/// GET `/groups/{id}/duels/{duelId}/rounds/{n}` through the real use-cases.
void main() {
  late _Store store;
  late _Sheets sheets;
  late _Picks picks;
  late InMemoryGroupRepository groups;

  setUp(() {
    store = _Store()
      ..room = _room()
      ..players = [for (var i = 1; i <= 10; i++) UserId(_player(i))];
    sheets = _Sheets();
    picks = _Picks();
    groups = InMemoryGroupRepository()
      ..seedGroup(storedGroup())
      ..seedMembership(
        storedMembership(id: kMemberMembershipId, userId: kMemberUserId),
      );
  });

  CompositionRoot rootWith({OwnerSwitches? switches}) {
    final clock = FixedClock(_now);
    return CompositionRoot.forTesting(
      getFriendDuelRound: GetFriendDuelRound(
        room: GetFriendDuel(
          store: store,
          sheets: sheets,
          groups: groups,
          profiles: _Profiles(),
          clock: clock,
        ),
        picks: picks,
        clock: clock,
      ),
      ownerSwitches: switches,
    );
  }

  Future<Response> read({
    String round = '1',
    AuthenticatedUser? principal,
    OwnerSwitches? switches,
    String groupId = kGroupId,
    String duelId = _duelId,
    HttpMethod method = HttpMethod.get,
  }) => route.onRequest(
    wireContext(
      root: rootWith(switches: switches),
      principal: principal ?? memberPrincipal(),
      method: method,
    ),
    groupId,
    duelId,
    round,
  );

  Future<FriendDuelRoundDto> dtoOf(Response response) async =>
      FriendDuelRoundDto.fromJson(await decodeBody(response));

  Future<void> expectRefusal(Response response, int status, String code) async {
    expect(response.statusCode, status);
    expect((await decodeBody(response))['code'], code);
  }

  test('a player reads a round; a pick shows once kicked off', () async {
    picks.fixtures = [
      _fixture(
        'done',
        _now.subtract(const Duration(hours: 3)),
        homeGoals: 2,
        awayGoals: 2,
      ),
      _fixture('ahead', _now.add(const Duration(hours: 1))),
    ];

    final response = await read();

    expect(response.statusCode, HttpStatus.ok);
    final dto = await dtoOf(response);
    final facing = H2hLeaguePolicy.opponentSlot(
      slot: 1,
      round: 1,
      capacity: 10,
    );
    expect(dto.round, 1);
    expect(dto.status, 'settled');
    expect(dto.opponentUserId, _player(facing + 1));
    expect(dto.opponentHidden, isFalse);
    final done = dto.fixtures.first;
    expect(done.state, 'finished');
    expect(done.mine!.points, 3);
    expect(done.theirs!.isDouble, isTrue);
    expect(done.theirsHidden, isFalse);
    final ahead = dto.fixtures.last;
    expect(ahead.state, 'not_started');
    expect(ahead.mine, isNotNull);
    expect(ahead.theirs, isNull);
    expect(ahead.theirsHidden, isTrue);
  });

  test('a secret opponent is neither named nor read', () async {
    sheets.sheet = _sheet(settled: 1, upcoming: 1);
    picks.fixtures = [_fixture('ahead', _now.add(const Duration(hours: 1)))];

    final dto = await dtoOf(await read(round: '2'));

    expect(dto.status, 'upcoming');
    expect(dto.opponentHidden, isTrue);
    expect(dto.opponentUserId, isNull);
    expect(picks.askedOpponent, isNull);
    expect(dto.fixtures.single.theirs, isNull);
  });

  test('a member without a seat reads no round', () async {
    sheets.sheet = _sheet(settled: 2, memberSeated: false);

    await expectRefusal(
      await read(),
      HttpStatus.unauthorized,
      'friend_duel.not_a_player',
    );
    expect(picks.reads, 0);
  });

  test('the final is for its two finalists', () async {
    sheets.sheet = _sheet(settled: 9, upcoming: 1);

    await expectRefusal(
      await read(round: '10'),
      HttpStatus.unauthorized,
      'friend_duel.not_your_round',
    );
    expect(picks.reads, 0);
  });

  test('a round the room does not have yet is a conflict', () async {
    await expectRefusal(
      await read(round: '5'),
      HttpStatus.conflict,
      'friend_duel.round_not_found',
    );
  });

  test('a round that is not a round number is a bad request', () async {
    for (final round in ['x', '01', '1.5', '0', '11']) {
      await expectRefusal(
        await read(round: round),
        HttpStatus.badRequest,
        'friend_duel.round_invalid',
      );
    }
    expect(picks.reads, 0);
  });

  test('someone outside the group is told it is not found', () async {
    store.players = [const UserId(kOwnerUserId)];

    await expectRefusal(
      await read(principal: nonMemberPrincipal()),
      HttpStatus.conflict,
      'friend_duel.not_found',
    );
  });

  test('a missing room is not found', () async {
    store.room = null;

    await expectRefusal(
      await read(),
      HttpStatus.conflict,
      'friend_duel.not_found',
    );
  });

  test('the room of another group in the path is not found', () async {
    await expectRefusal(
      await read(groupId: _otherGroupId),
      HttpStatus.conflict,
      'friend_duel.not_found',
    );
  });

  test('a malformed room id is a bad request', () async {
    final response = await read(duelId: 'x');

    expect(response.statusCode, HttpStatus.badRequest);
  });

  test('a failed pick read is answered as it is', () async {
    picks.failure = const AppError.transient('db.down', 'down');

    await expectRefusal(await read(), HttpStatus.serviceUnavailable, 'db.down');
  });

  test('the switch off refuses the read', () async {
    await expectRefusal(
      await read(switches: const _Closed()),
      HttpStatus.conflict,
      'friend_duels.paused',
    );
    expect(picks.reads, 0);
  });

  test('a root without the rooms answers 503', () async {
    final response = await route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(),
        principal: memberPrincipal(),
        method: HttpMethod.get,
      ),
      kGroupId,
      _duelId,
      '1',
    );

    await expectRefusal(
      response,
      HttpStatus.serviceUnavailable,
      'friend_duels.unavailable',
    );
  });

  test('only GET is served', () async {
    final response = await read(method: HttpMethod.post);

    expect(response.statusCode, HttpStatus.methodNotAllowed);
    expect(picks.reads, 0);
  });
}
