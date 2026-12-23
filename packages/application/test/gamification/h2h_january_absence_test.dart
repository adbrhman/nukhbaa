/// The January 2027 rules through [RunH2hAbsence] (NK449c).
library;

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'h2h_fakes.dart';

const _top = H2hLeagueId('11111111-1111-4111-8111-000000000001');
const _low = H2hLeagueId('11111111-1111-4111-8111-000000000017');
const _round1 = H2hRoundId('22222222-2222-4222-8222-000000000001');
const _round2 = H2hRoundId('22222222-2222-4222-8222-000000000002');

final _month = DateTime.utc(2027);
final _e = [for (var i = 0; i < 4; i++) userNo(100 + i)];
final _reserve = userNo(900);

final class _World {
  _World({int lowSeats = 4, bool withReserve = true}) {
    final y = [for (var i = 0; i < lowSeats; i++) userNo(300 + i)];
    leagues.months[_month] = H2hMonthInfo(
      monthStart: _month,
      isPilot: false,
      seatedCount: 4 + lowSeats,
    );
    leagues.drawn[_month] = [
      for (final (id, division, index) in [
        (_top, H2hDivision.first, 0),
        (_low, H2hDivision.second, 7),
      ])
        H2hDrawnGroup(
          leagueId: id,
          group: H2hDrawGroup(
            division: division,
            groupIndex: index,
            seats: const <H2hDrawSeat>[],
          ),
        ),
    ];
    for (final (id, n) in [(_round1, 1), (_round2, 2)]) {
      rounds.addRound(
        H2hRound(
          id: id,
          monthStart: _month,
          number: n,
          day: DateTime.utc(2027, 1, n),
          fixtureCount: 8,
          approvedBy: null,
          lockedAt: n == 1 ? DateTime.utc(2027, 1, 1, 12) : null,
        ),
      );
    }
    rounds.dayOf(DateTime.utc(2027, 1, 2), 8, DateTime.utc(2027, 1, 2, 15));
    moves.present = {..._e.skip(1), ...y, _reserve};
    for (final (id, users) in [(_top, _e), (_low, y)]) {
      sheets.sheets[id] = H2hGroupSheet(
        members: [
          for (var s = 0; s < users.length; s++)
            H2hMember(
              userId: users[s],
              slot: s,
              joinedAt: _month,
              fromRound: 1,
            ),
        ],
        scores: const <H2hRoundScore>[],
        settledRounds: const {1},
        voidRounds: const <int>{},
      );
    }
    if (withReserve) {
      reserves.users.add(_reserve);
    }
  }

  final FakeH2hLeagueStore leagues = FakeH2hLeagueStore();
  final FakeH2hRoundStore rounds = FakeH2hRoundStore();
  final FakeH2hSheetReader sheets = FakeH2hSheetReader();
  final _Moves moves = _Moves();
  final _Reserves reserves = _Reserves();
  final _Newcomers newcomers = _Newcomers();

  Future<H2hAbsenceRun> run() async {
    final job = RunH2hAbsence(
      leagues: leagues,
      rounds: rounds,
      sheets: sheets,
      moves: moves,
      sender: _Sender(),
      idGenerator: SequenceIds(),
      reserves: reserves,
      newcomers: newcomers,
    );
    final result = await job.call(now: DateTime.utc(2027, 1, 2, 14, 30));
    return (result as Ok<H2hAbsenceRun>).value;
  }
}

final class _Moves implements H2hSeatMoveStore {
  Set<UserId> present = {};
  final List<H2hSeatMove> moves = [];

  @override
  Future<Result<List<H2hSeatMove>>> movesOf(DateTime monthStart) async =>
      Result.ok(List.of(moves));

  @override
  Future<Result<List<H2hRoundAttendance>>> attendance(
    List<H2hRound> rounds,
  ) async => Result.ok([
    for (final r in rounds)
      if (r.locked)
        H2hRoundAttendance(
          roundId: r.id,
          fixtures: 8,
          lastKickoff: DateTime.utc(2027, 1, 1, 20),
          present: present,
        ),
  ]);

  @override
  Future<Result<Map<H2hRoundId, H2hRoundExcusal>>> excusals(
    List<H2hRound> rounds,
  ) async => const Result.ok({});

  @override
  Future<Result<List<H2hCandidateFacts>>> candidateFacts({
    required DateTime lastDay,
    required List<UserId> users,
  }) async => const Result.ok([]);

  @override
  Future<Result<void>> recordMove({
    required H2hSeatMove move,
    required String logId,
  }) async {
    moves.add(move);
    return const Result.ok(null);
  }

  @override
  Future<Result<bool>> excuse({
    required H2hRoundId roundId,
    required String reason,
    required UserId by,
    required String logId,
  }) async => const Result.ok(false);

  @override
  Future<Result<bool>> recordWarning({
    required H2hRoundId roundId,
    required UserId userId,
  }) async => const Result.ok(true);

  @override
  Future<Result<List<({H2hRoundId roundId, UserId userId, DateTime at})>>>
  warningsOf(List<H2hRound> rounds) async => const Result.ok([]);

  @override
  Future<Result<List<String>>> pushTokensOf(UserId userId) async =>
      Result.ok(['token-${userId.value}']);
}

final class _Reserves implements H2hReserveStore {
  final List<UserId> users = [];
  final List<H2hReserveMove> moves = [];

  @override
  Future<Result<List<UserId>>> reservesOf(DateTime monthStart) async =>
      Result.ok(users);

  @override
  Future<Result<List<H2hReserveMove>>> movesOf(DateTime monthStart) async =>
      Result.ok(List.of(moves));

  @override
  Future<Result<void>> recordMove({
    required H2hReserveMove move,
    required String logId,
  }) async {
    moves.add(move);
    return const Result.ok(null);
  }
}

final class _Newcomers implements H2hNewcomerStore {
  final List<int> opened = [];

  @override
  Future<Result<List<UserId>>> newcomersOf(DateTime monthStart) async =>
      const Result.ok([]);

  @override
  Future<Result<H2hOpenSeat?>> openSeatOf(
    DateTime monthStart,
    UserId userId,
  ) async => const Result.ok(null);

  @override
  Future<Result<int>> nextExtraIndexOf(DateTime monthStart) async =>
      const Result.ok(8);

  @override
  Future<Result<void>> openGroup({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required int groupIndex,
  }) async {
    opened.add(groupIndex);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> seatLate({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required UserId userId,
    required int slot,
    required int fromRound,
  }) async => const Result.ok(null);
}

final class _Sender implements PushSender {
  @override
  Future<Result<List<String>>> send({
    required List<String> tokens,
    required String title,
    required String body,
    String? link,
  }) async => const Result.ok(<String>[]);
}

void main() {
  test('a reserve takes the seat from round 1 and the absent player a vacant '
      'seat past group 16', () async {
    final world = _World();

    expect((await world.run()).moved, 1);

    final move = world.reserves.moves.single;
    expect(move.outUser, _e[0]);
    expect(move.inUser, _reserve);
    expect(move.fromRound, 1);
    expect(move.landing?.leagueId, _low);
    expect(move.landing?.slot, 4);
    expect(world.newcomers.opened, isEmpty);
  });

  test('with every seat past group 16 taken, a new last group opens', () async {
    final world = _World(lowSeats: 20);

    expect((await world.run()).moved, 1);

    expect(world.newcomers.opened, [8]);
    expect(world.reserves.moves.single.landing?.slot, 0);
  });

  test('without a reserve a substitute past group 16 swaps seats', () async {
    final world = _World(withReserve: false);

    expect((await world.run()).moved, 1);

    expect(world.moves.moves.single.outUser, _e[0]);
    expect(world.moves.moves.single.fromRound, 1);
    expect(world.reserves.moves, isEmpty);
  });
}
