import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../group/fakes.dart';
import 'friend_duel_fakes.dart';

const _groupId = '11111111-1111-1111-1111-111111111111';
const _duelId = '33333333-3333-3333-3333-333333333333';
const _otherDuelId = '44444444-4444-4444-4444-444444444444';
const _owner = '00000000-0000-4000-8341-0000000000aa';
const _stranger = 'cccccccc-0000-0000-0000-000000000001';
const _groupOnly = 'dddddddd-0000-0000-0000-000000000001';

/// Player [n] of the room: 1 is the creator, 10 the last to sit.
String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

final DateTime _now = DateTime.utc(2026, 12, 10, 12);

FriendDuel _room() {
  final created = FriendDuel.create(
    id: const FriendDuelId(_duelId),
    groupId: const GroupId(_groupId),
    creatorId: UserId(_p(1)),
    name: 'Friday Duel',
    size: 10,
    createdAt: DateTime.utc(2026, 12, 1),
  );
  return (created as Ok<FriendDuel>).value;
}

FriendDuel _approved() {
  final full = (_room().markFull() as Ok<FriendDuel>).value;
  return (full.approve(by: const UserId(_owner), at: DateTime.utc(2026, 12, 5))
          as Ok<FriendDuel>)
      .value;
}

FriendDuel _finished() {
  final inFinal = (_approved().startFinal() as Ok<FriendDuel>).value;
  return (inFinal.finish() as Ok<FriendDuel>).value;
}

/// The finalists when players 10 and 9 play the final: player 9 wins it on
/// points.
List<FriendDuelFinalist> _finalists() => [
  FriendDuelFinalist(
    userId: UserId(_p(10)),
    finalPoints: 4,
    finalPredicted: 3,
    roomCorrect: 20,
    monthlyRank: 3,
  ),
  FriendDuelFinalist(
    userId: UserId(_p(9)),
    finalPoints: 6,
    finalPredicted: 3,
    roomCorrect: 10,
    monthlyRank: 8,
  ),
];

/// The seats: player n holds seat n - 1.
List<H2hMember> _seats({int count = 10}) => [
  for (var i = 1; i <= count; i++)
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
  int seats = 10,
  Map<int, int> counts = const <int, int>{},
}) {
  final started = settled + live;
  return FriendDuelSheet(
    members: _seats(count: seats),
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
    fixtureCounts: counts,
  );
}

final class _Sheets implements FriendDuelSheetReader {
  _Sheets(this.sheet);

  FriendDuelSheet sheet;
  List<FriendDuelFinalist> finalists = const <FriendDuelFinalist>[];
  AppError? failSheet;
  AppError? failFinalists;
  int sheetReads = 0;
  int finalistReads = 0;
  List<UserId> lastPlayers = const <UserId>[];

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async {
    sheetReads++;
    final failure = failSheet;
    return failure != null ? Result.err(failure) : Result.ok(sheet);
  }

  @override
  Future<Result<List<FriendDuelFinalist>>> finalistsOf({
    required FriendDuel duel,
    required List<UserId> players,
  }) async {
    finalistReads++;
    lastPlayers = players;
    final failure = failFinalists;
    return failure != null ? Result.err(failure) : Result.ok(finalists);
  }
}

final class _Profiles implements WeeklyLeagueProfileReader {
  AppError? failWith;
  List<UserId> asked = const <UserId>[];

  @override
  Future<Result<Map<UserId, WeeklyLeagueMemberProfile>>> profilesOf(
    List<UserId> userIds,
  ) async {
    asked = userIds;
    final failure = failWith;
    if (failure != null) {
      return Result.err(failure);
    }
    return Result.ok({
      for (final id in userIds)
        id: WeeklyLeagueMemberProfile(displayName: 'name ${id.value}'),
    });
  }
}

/// A harness over [room] (an approved one by default) seating [seated]
/// players. Player 2 and [_groupOnly] are in the group; the other players
/// left it (or never were) and the stranger is nowhere.
({
  GetFriendDuel useCase,
  InMemoryFriendDuelStore store,
  _Sheets sheets,
  _Profiles profiles,
})
_harness({FriendDuel? room, FriendDuelSheet? sheet, int seated = 10}) {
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
  store.rooms.add(room ?? _approved());
  store.players[_duelId] = <String>[for (var i = 1; i <= seated; i++) _p(i)];
  final sheets = _Sheets(sheet ?? _sheet());
  final profiles = _Profiles();
  final useCase = GetFriendDuel(
    store: store,
    sheets: sheets,
    groups: groups,
    profiles: profiles,
    clock: FakeClock(_now),
  );
  return (useCase: useCase, store: store, sheets: sheets, profiles: profiles);
}

Future<Result<FriendDuelReading>> _read(
  GetFriendDuel useCase,
  String userId, {
  String duelId = _duelId,
}) => useCase.call(
  principal: principalUser(userId: userId),
  duelId: duelId,
);

FriendDuelReading _ok(Result<FriendDuelReading> result) =>
    (result as Ok<FriendDuelReading>).value;

String _code(Result<FriendDuelReading> result) =>
    (result as Err<FriendDuelReading>).error.code;

void main() {
  group('GetFriendDuel', () {
    test('a member of the group reads a room still gathering', () async {
      final h = _harness(room: _room(), seated: 4);
      final reading = _ok(await _read(h.useCase, _groupOnly));
      expect(reading.members, [for (var i = 1; i <= 4; i++) UserId(_p(i))]);
      expect(reading.isMember, isFalse);
      expect(reading.placings, isEmpty);
      expect(reading.rounds, isEmpty);
      expect(reading.finalMatch, isNull);
      expect(reading.profiles.keys, reading.members);
      expect(h.sheets.sheetReads, 0);
    });

    test('a player who left the group still reads the room', () async {
      final h = _harness(room: _room(), seated: 4);
      final reading = _ok(await _read(h.useCase, _p(3)));
      expect(reading.isMember, isTrue);
      expect(reading.members.first, UserId(_p(1)));
    });

    test(
      'a stranger, a deleted room and a missing room are not found',
      () async {
        final h = _harness();
        expect(
          _code(await _read(h.useCase, _stranger)),
          'friend_duel.not_found',
        );
        expect(
          _code(await _read(h.useCase, _p(2), duelId: _otherDuelId)),
          'friend_duel.not_found',
        );
        final deleted = _harness(
          room:
              (_approved().delete(DateTime.utc(2026, 12, 6)) as Ok<FriendDuel>)
                  .value,
        );
        expect(
          _code(await _read(deleted.useCase, _p(2))),
          'friend_duel.not_found',
        );
        expect(h.sheets.sheetReads, 0);
        expect(deleted.sheets.sheetReads, 0);
      },
    );

    test('a malformed room id is a validation error', () async {
      final h = _harness();
      final result = await _read(h.useCase, _p(2), duelId: 'not-a-uuid');
      expect(
        (result as Err<FriendDuelReading>).error.kind,
        ErrorKind.validation,
      );
    });

    test(
      'the table ranks the settled rounds, the creator listed first',
      () async {
        final h = _harness(sheet: _sheet(settled: 3));
        final reading = _ok(await _read(h.useCase, _p(2)));
        expect(reading.isMember, isTrue);
        expect(reading.members.first, UserId(_p(1)));
        expect(reading.members, hasLength(10));
        expect(reading.placings, hasLength(10));
        expect(reading.placings.first.rank, 1);
        expect(reading.placings.first.standing.userId, UserId(_p(10)));
        expect(reading.placings.first.standing.won, 3);
        expect(reading.profiles, hasLength(10));
        expect(h.sheets.sheetReads, 1);
      },
    );

    test(
      'a group member who holds no seat sees the table, not the rounds',
      () async {
        final h = _harness(sheet: _sheet(settled: 2));
        final reading = _ok(await _read(h.useCase, _groupOnly));
        expect(reading.isMember, isFalse);
        expect(reading.placings, hasLength(10));
        expect(reading.rounds, isEmpty);
      },
    );

    test('a suspended room is read as it stands', () async {
      final h = _harness(
        room: (_approved().suspend(DateTime.utc(2026, 12, 6)) as Ok<FriendDuel>)
            .value,
        sheet: _sheet(settled: 1),
      );
      final reading = _ok(await _read(h.useCase, _p(2)));
      expect(reading.duel.isSuspended, isTrue);
      expect(reading.placings, hasLength(10));
    });

    test(
      'the opponent stays secret until the first kickoff of the round',
      () async {
        final h = _harness(
          sheet: _sheet(
            settled: 1,
            live: 1,
            upcoming: 1,
            kickoffs: {2: _now.add(const Duration(hours: 1))},
          ),
        );
        final reading = _ok(await _read(h.useCase, _p(2)));
        expect(reading.rounds.map((r) => r.round), [1, 2, 3]);

        final settled = reading.rounds[0];
        final facing = H2hLeaguePolicy.opponentSlot(
          slot: 1,
          round: 1,
          capacity: 10,
        );
        expect(settled.status, FriendDuelRoundStatus.settled);
        expect(settled.opponentHidden, isFalse);
        expect(settled.opponentId, UserId(_p(facing + 1)));
        expect(settled.match!.points, 2);

        final live = reading.rounds[1];
        expect(live.status, FriendDuelRoundStatus.live);
        expect(live.opponentHidden, isTrue);
        expect(live.opponentId, isNull);
        expect(live.match, isNull);
        expect(live.ownPoints, 2);
        expect(live.revealsAt, _now.add(const Duration(hours: 1)));

        final upcoming = reading.rounds[2];
        expect(upcoming.status, FriendDuelRoundStatus.upcoming);
        expect(upcoming.opponentHidden, isTrue);
        expect(upcoming.ownPoints, isNull);
        expect(upcoming.revealsAt, isNull);
      },
    );

    test('each round carries its fixture count and first kickoff, its '
        'opponent secret or not', () async {
      final first = _now.subtract(const Duration(days: 1));
      final second = _now.add(const Duration(hours: 1));
      final h = _harness(
        sheet: _sheet(
          settled: 1,
          live: 1,
          upcoming: 1,
          kickoffs: {1: first, 2: second},
          counts: {1: 6, 2: 5, 3: 7},
        ),
      );
      final rounds = _ok(await _read(h.useCase, _p(2))).rounds;
      expect(rounds.map((r) => r.opponentHidden), [false, true, true]);
      expect(rounds.map((r) => r.fixtureCount), [6, 5, 7]);
      expect(rounds.map((r) => r.firstKickoff), [first, second, null]);
    });

    test('the opponent is named once the first kickoff has come', () async {
      final h = _harness(
        sheet: _sheet(
          settled: 1,
          live: 1,
          kickoffs: {2: _now.subtract(const Duration(hours: 1))},
        ),
      );
      final reading = _ok(await _read(h.useCase, _p(2)));
      final live = reading.rounds[1];
      expect(live.status, FriendDuelRoundStatus.live);
      expect(live.opponentHidden, isFalse);
      expect(live.opponentId, isNotNull);
      expect(live.match!.round, 2);
      // A live round is the player's own match, not a row of the table.
      expect(reading.placings.first.standing.won, 1);
    });

    test(
      'the kickoff itself names the opponent; no kickoff keeps it secret',
      () {
        bool secret(FriendDuelRoundStatus status, DateTime? kickoff) =>
            friendDuelOpponentSecret(
              status: status,
              firstKickoff: kickoff,
              now: _now,
            );
        expect(secret(FriendDuelRoundStatus.live, _now), isFalse);
        expect(
          secret(
            FriendDuelRoundStatus.live,
            _now.add(const Duration(seconds: 1)),
          ),
          isTrue,
        );
        expect(secret(FriendDuelRoundStatus.live, null), isTrue);
        expect(secret(FriendDuelRoundStatus.upcoming, _now), isTrue);
        expect(secret(FriendDuelRoundStatus.settled, null), isFalse);
      },
    );

    test('the final waits for every round of the room', () async {
      final eight = _harness(sheet: _sheet(settled: 8, live: 1));
      expect(_ok(await _read(eight.useCase, _p(2))).finalMatch, isNull);

      final nine = _harness(sheet: _sheet(settled: 9));
      final reading = _ok(await _read(nine.useCase, _p(2)));
      final finalMatch = reading.finalMatch!;
      expect(finalMatch.round, 10);
      expect(finalMatch.first, UserId(_p(10)));
      expect(finalMatch.second, UserId(_p(9)));
      expect(finalMatch.status, isNull);
      expect(finalMatch.decision, isNull);
      expect(nine.sheets.finalistReads, 0);
    });

    test('the final is decided once its round is settled', () async {
      final h = _harness(sheet: _sheet(settled: 10));
      h.sheets.finalists = [
        FriendDuelFinalist(
          userId: UserId(_p(10)),
          finalPoints: 4,
          finalPredicted: 3,
          roomCorrect: 20,
          monthlyRank: 3,
        ),
        FriendDuelFinalist(
          userId: UserId(_p(9)),
          finalPoints: 6,
          finalPredicted: 3,
          roomCorrect: 10,
          monthlyRank: 8,
        ),
      ];
      final finalMatch = _ok(await _read(h.useCase, _p(2))).finalMatch!;
      expect(finalMatch.status, FriendDuelRoundStatus.settled);
      expect(finalMatch.decision!.winner, UserId(_p(9)));
      expect(finalMatch.decision!.outcome, FriendDuelFinalOutcome.points);
      expect(h.sheets.lastPlayers, [UserId(_p(10)), UserId(_p(9))]);
    });

    test('a finished room carries the champion stored for it', () async {
      final h = _harness(room: _finished(), sheet: _sheet(settled: 10));
      h.sheets.finalists = _finalists();
      h.store.champions[_duelId] = _p(10);

      final reading = _ok(await _read(h.useCase, _p(2)));

      // The stored champion is not the final as it computes now (player 9).
      expect(reading.championId, UserId(_p(10)));
      expect(reading.finalMatch!.decision!.winner, UserId(_p(9)));
    });

    test('a room that is not finished carries no champion', () async {
      final h = _harness(sheet: _sheet(settled: 3));
      h.store.champions[_duelId] = _p(10);

      expect(_ok(await _read(h.useCase, _p(2))).championId, isNull);
    });

    test('a failing champion read comes back as it is', () async {
      final h = _harness(room: _finished(), sheet: _sheet(settled: 10));
      h.sheets.finalists = _finalists();
      h.store.failChampionWith = const AppError.transient('db.down', 'down');

      expect(_code(await _read(h.useCase, _p(2))), 'db.down');
    });

    test('a final with no figures for a finalist is an error', () async {
      final h = _harness(sheet: _sheet(settled: 10));
      h.sheets.finalists = [
        FriendDuelFinalist(
          userId: UserId(_p(10)),
          finalPoints: 4,
          finalPredicted: 3,
          roomCorrect: 20,
          monthlyRank: 3,
        ),
      ];
      expect(
        _code(await _read(h.useCase, _p(2))),
        'friend_duel.final_figures_missing',
      );
    });

    test('a sheet that is not a complete draw is refused', () async {
      final h = _harness(sheet: _sheet(settled: 1, seats: 9));
      expect(
        _code(await _read(h.useCase, _p(2))),
        'friend_duel.sheet_inconsistent',
      );
    });

    test('a failing read comes back as it is', () async {
      const failure = AppError.transient('db.down', 'down');
      final missing = _harness();
      missing.store.failFindWith = failure;
      expect(_code(await _read(missing.useCase, _p(2))), 'db.down');

      final sheet = _harness();
      sheet.sheets.failSheet = failure;
      expect(_code(await _read(sheet.useCase, _p(2))), 'db.down');

      final finalists = _harness(sheet: _sheet(settled: 10));
      finalists.sheets.failFinalists = failure;
      expect(_code(await _read(finalists.useCase, _p(2))), 'db.down');

      final profiles = _harness();
      profiles.profiles.failWith = failure;
      expect(_code(await _read(profiles.useCase, _p(2))), 'db.down');

      final gathering = _harness(room: _room(), seated: 4);
      gathering.profiles.failWith = failure;
      expect(_code(await _read(gathering.useCase, _groupOnly)), 'db.down');
    });
  });
}
