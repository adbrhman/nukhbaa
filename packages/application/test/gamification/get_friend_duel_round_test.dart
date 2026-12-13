import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _owner = '00000000-0000-4000-8341-0000000000aa';
const _groupOnly = 'dddddddd-0000-0000-0000-000000000001';

/// Player [n] of the room: 1 is the creator, 10 the last to sit.
String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

final DateTime _now = DateTime.utc(2026, 12, 10, 12);

FriendDuel _approved() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_p(1)),
    name: 'Friday Duel',
    size: 10,
    createdAt: DateTime.utc(2026, 12, 1),
  );
  final full =
      ((created as Ok<FriendDuel>).value.markFull() as Ok<FriendDuel>).value;
  return (full.approve(by: const UserId(_owner), at: DateTime.utc(2026, 12, 5))
          as Ok<FriendDuel>)
      .value;
}

List<H2hMember> _seats() => [
  for (var i = 1; i <= 10; i++)
    H2hMember(
      userId: UserId(_p(i)),
      slot: i - 1,
      joinedAt: DateTime.utc(2026, 12, 1, i),
    ),
];

H2hRoundRef _ref(int number) =>
    H2hRoundRef(number: number, day: DateTime.utc(2026, 12, 5 + number));

/// A sheet whose rounds `1 .. settled` are settled, the next [live] are
/// started and not settled, and the next [upcoming] are not started. A
/// player's points in every round are his number, so the higher number wins
/// each match.
FriendDuelSheet _sheet({
  int settled = 0,
  int live = 0,
  int upcoming = 0,
  Map<int, DateTime> kickoffs = const <int, DateTime>{},
}) {
  final started = settled + live;
  return FriendDuelSheet(
    members: _seats(),
    rounds: [for (var n = 1; n <= started + upcoming; n++) _ref(n)],
    lockedRounds: {for (var n = 1; n <= started; n++) n},
    settledRounds: {for (var n = 1; n <= settled; n++) n},
    scores: [
      for (var n = 1; n <= started; n++)
        for (var i = 1; i <= 10; i++)
          H2hRoundScore(
            userId: UserId(_p(i)),
            round: n,
            points: i,
            exactCount: 0,
            predictedCount: 3,
          ),
    ],
    firstKickoffs: kickoffs,
  );
}

final class _Sheets implements FriendDuelSheetReader {
  _Sheets(this.sheet);

  final FriendDuelSheet sheet;

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async => const Result.ok(<FriendDuelFinalist>[]);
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

/// A pick reader that hands back [fixtures] as they are -- the opponent's
/// picks included, whatever the asked opponent and clock -- and remembers
/// what it was asked, so a test can prove the use-case withholds on its own.
final class _Picks implements FriendDuelPickReader {
  List<H2hRoundFixture> fixtures = const <H2hRoundFixture>[];
  AppError? failWith;
  int reads = 0;
  int? lastRound;
  UserId? lastReader;
  UserId? lastOpponent;
  DateTime? lastNow;

  @override
  Future<Result<List<H2hRoundFixture>>> fixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required UserId? opponent,
    required DateTime nowUtc,
  }) async {
    reads++;
    lastRound = round;
    lastReader = reader;
    lastOpponent = opponent;
    lastNow = nowUtc;
    final failure = failWith;
    return failure != null ? Result.err(failure) : Result.ok(fixtures);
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

const H2hFixturePick _mine = H2hFixturePick(
  homeGoals: 2,
  awayGoals: 1,
  isDouble: false,
  points: 3,
  exact: false,
);

const H2hFixturePick _theirs = H2hFixturePick(
  homeGoals: 0,
  awayGoals: 0,
  isDouble: true,
  points: null,
  exact: false,
);

H2hRoundFixture _fixture(
  String id,
  DateTime? kickoff, {
  bool counted = true,
  int? homeGoals,
  int? awayGoals,
}) => H2hRoundFixture(
  fixtureId: id,
  homeTeam: 'Home $id',
  awayTeam: 'Away $id',
  homeTeamId: null,
  awayTeamId: null,
  kickoffAt: kickoff,
  counted: counted,
  homeGoals: homeGoals,
  awayGoals: awayGoals,
  mine: _mine,
  theirs: _theirs,
);

({GetFriendDuelRound useCase, _Picks picks}) _harness(FriendDuelSheet sheet) {
  final groups = InMemoryGroupRepository();
  for (final entry in {_p(2): 1, _groupOnly: 2}.entries) {
    final membership = GroupMembership.join(
      id: GroupMembershipId(
        '22222222-2222-2222-2222-22222222222${entry.value}',
      ),
      groupId: const GroupId(_groupId),
      userId: UserId(entry.key),
      joinedAt: DateTime.utc(2026, 12, 1),
    );
    groups.seedMembership((membership as Ok<GroupMembership>).value);
  }
  final store = InMemoryFriendDuelStore();
  store.rooms.add(_approved());
  store.players[_duelId] = <String>[for (var i = 1; i <= 10; i++) _p(i)];
  final clock = FakeClock(_now);
  final picks = _Picks();
  final useCase = GetFriendDuelRound(
    room: GetFriendDuel(
      store: store,
      sheets: _Sheets(sheet),
      groups: groups,
      profiles: _Profiles(),
      clock: clock,
    ),
    picks: picks,
    clock: clock,
  );
  return (useCase: useCase, picks: picks);
}

Future<Result<FriendDuelRoundPicks>> _read(
  GetFriendDuelRound useCase,
  String userId,
  int round,
) => useCase.call(
  principal: principalUser(userId: userId),
  duelId: _duelId,
  round: round,
);

FriendDuelRoundPicks _ok(Result<FriendDuelRoundPicks> result) =>
    (result as Ok<FriendDuelRoundPicks>).value;

String _code(Result<FriendDuelRoundPicks> result) =>
    (result as Err<FriendDuelRoundPicks>).error.code;

void main() {
  group('GetFriendDuelRound', () {
    test('a group member who holds no seat reads no round', () async {
      final h = _harness(_sheet(settled: 2));
      expect(
        _code(await _read(h.useCase, _groupOnly, 1)),
        'friend_duel.not_a_player',
      );
      expect(h.picks.reads, 0);
    });

    test('a stranger finds no room', () async {
      final h = _harness(_sheet(settled: 2));
      final stranger = await h.useCase.call(
        principal: principalUser(
          userId: 'cccccccc-0000-0000-0000-000000000001',
        ),
        duelId: _duelId,
        round: 1,
      );
      expect(_code(stranger), 'friend_duel.not_found');
      expect(h.picks.reads, 0);
    });

    test('a round outside 1 .. size is a validation error', () async {
      final h = _harness(_sheet(settled: 2));
      for (final round in [0, 11, -1]) {
        final result = await _read(h.useCase, _p(2), round);
        expect(
          (result as Err<FriendDuelRoundPicks>).error.kind,
          ErrorKind.validation,
        );
      }
      expect(h.picks.reads, 0);
    });

    test('a round the room does not have yet is not found', () async {
      final h = _harness(_sheet(settled: 2));
      expect(
        _code(await _read(h.useCase, _p(2), 5)),
        'friend_duel.round_not_found',
      );
      expect(
        _code(await _read(h.useCase, _p(2), 10)),
        'friend_duel.round_not_found',
      );
      expect(h.picks.reads, 0);
    });

    test(
      'a settled round names the opponent and shows kicked-off picks',
      () async {
        final h = _harness(_sheet(settled: 2));
        final started = _now.subtract(const Duration(hours: 3));
        h.picks.fixtures = [_fixture('f1', started)];
        final round = _ok(await _read(h.useCase, _p(2), 1));

        final facing = H2hLeaguePolicy.opponentSlot(
          slot: 1,
          round: 1,
          capacity: 10,
        );
        expect(round.round, 1);
        expect(round.status, FriendDuelRoundStatus.settled);
        expect(round.opponentHidden, isFalse);
        expect(round.opponentId, UserId(_p(facing + 1)));
        expect(h.picks.lastRound, 1);
        expect(h.picks.lastReader, UserId(_p(2)));
        expect(h.picks.lastOpponent, UserId(_p(facing + 1)));
        expect(h.picks.lastNow, _now);
        final line = round.fixtures.single;
        expect(line.mine, _mine);
        expect(line.theirs, _theirs);
        expect(line.theirsHidden, isFalse);
      },
    );

    test('the opponent pick of a fixture not kicked off is withheld', () async {
      final h = _harness(_sheet(settled: 2));
      h.picks.fixtures = [
        _fixture('past', _now.subtract(const Duration(minutes: 1))),
        _fixture('exact', _now),
        _fixture('ahead', _now.add(const Duration(minutes: 1))),
        _fixture('none', null),
      ];
      final round = _ok(await _read(h.useCase, _p(2), 1));
      final byId = {for (final f in round.fixtures) f.fixtureId: f};
      expect(byId['past']!.theirs, _theirs);
      expect(byId['exact']!.theirs, _theirs);
      expect(byId['ahead']!.theirs, isNull);
      expect(byId['ahead']!.theirsHidden, isTrue);
      expect(byId['none']!.theirs, isNull);
      expect(byId['none']!.theirsHidden, isTrue);
      // The player's own pick is never withheld.
      expect(byId['ahead']!.mine, _mine);
      expect(byId['none']!.mine, _mine);
    });

    test(
      'while the opponent is secret no pick of theirs is read or shown',
      () async {
        final h = _harness(
          _sheet(
            settled: 1,
            live: 1,
            kickoffs: {2: _now.add(const Duration(hours: 1))},
          ),
        );
        h.picks.fixtures = [
          _fixture('past', _now.subtract(const Duration(hours: 1))),
        ];
        final round = _ok(await _read(h.useCase, _p(2), 2));
        expect(round.status, FriendDuelRoundStatus.live);
        expect(round.opponentHidden, isTrue);
        expect(round.opponentId, isNull);
        expect(h.picks.lastOpponent, isNull);
        final line = round.fixtures.single;
        expect(line.mine, _mine);
        expect(line.theirs, isNull);
        expect(line.theirsHidden, isTrue);
      },
    );

    test('a round not started yet shows own picks only', () async {
      final h = _harness(_sheet(settled: 1, upcoming: 1));
      h.picks.fixtures = [
        _fixture('ahead', _now.add(const Duration(hours: 5))),
      ];
      final round = _ok(await _read(h.useCase, _p(2), 2));
      expect(round.status, FriendDuelRoundStatus.upcoming);
      expect(round.opponentHidden, isTrue);
      expect(h.picks.lastOpponent, isNull);
      expect(round.fixtures.single.theirs, isNull);
      expect(round.fixtures.single.mine, _mine);
    });

    test('a fixture state follows the public league rule', () async {
      final h = _harness(_sheet(settled: 2));
      final earlier = _now.subtract(const Duration(hours: 3));
      h.picks.fixtures = [
        _fixture('ahead', _now.add(const Duration(minutes: 1))),
        _fixture('nokick', null),
        _fixture('exact', _now),
        _fixture('past', _now.subtract(const Duration(hours: 1))),
        _fixture('done', earlier, homeGoals: 2, awayGoals: 2),
        _fixture('half', earlier, homeGoals: 1),
        _fixture('void', earlier, counted: false, homeGoals: 1, awayGoals: 0),
        _fixture(
          'voidahead',
          _now.add(const Duration(hours: 2)),
          counted: false,
        ),
      ];
      final round = _ok(await _read(h.useCase, _p(2), 1));
      final byId = {for (final f in round.fixtures) f.fixtureId: f.state};
      expect(byId['ahead'], H2hFixtureState.notStarted);
      expect(byId['nokick'], H2hFixtureState.notStarted);
      expect(byId['exact'], H2hFixtureState.live);
      expect(byId['past'], H2hFixtureState.live);
      expect(byId['done'], H2hFixtureState.finished);
      expect(byId['half'], H2hFixtureState.live);
      expect(byId['void'], H2hFixtureState.voided);
      expect(byId['voidahead'], H2hFixtureState.voided);
    });

    test('only the two finalists read the final', () async {
      // Player 10 wins every match, player 9 all but one: the final is
      // 10 against 9.
      final h = _harness(_sheet(settled: 9, upcoming: 1));
      h.picks.fixtures = [
        _fixture('past', _now.subtract(const Duration(hours: 1))),
      ];
      final first = _ok(await _read(h.useCase, _p(10), 10));
      expect(first.round, 10);
      expect(first.status, FriendDuelRoundStatus.upcoming);
      expect(first.opponentId, UserId(_p(9)));
      expect(h.picks.lastOpponent, UserId(_p(9)));
      expect(first.fixtures.single.theirs, _theirs);

      final second = _ok(await _read(h.useCase, _p(9), 10));
      expect(second.opponentId, UserId(_p(10)));

      expect(
        _code(await _read(h.useCase, _p(5), 10)),
        'friend_duel.not_your_round',
      );
    });

    test('the final does not exist before the table is complete', () async {
      final h = _harness(_sheet(settled: 3));
      expect(
        _code(await _read(h.useCase, _p(10), 10)),
        'friend_duel.round_not_found',
      );
      expect(h.picks.reads, 0);
    });

    test('a failing reader is returned as it is', () async {
      final h = _harness(_sheet(settled: 2));
      h.picks.failWith = const AppError.transient('db.down', 'down');
      expect(_code(await _read(h.useCase, _p(2), 1)), 'db.down');
    });
  });
}
