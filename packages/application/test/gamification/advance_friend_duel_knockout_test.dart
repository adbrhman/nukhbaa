import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'friend_duel_fakes.dart';

// NKtlg04b
const _duelId = FriendDuelId('33333333-3333-3333-3333-333333333333');

String _p(int n) => 'aaaaaaaa-0000-0000-0000-${n.toString().padLeft(12, '0')}';

FriendDuelTeamId _t(int n) => FriendDuelTeamId(
  'eeeeeeee-0000-0000-0000-${n.toString().padLeft(12, '0')}',
);

/// The six players of team [team] (1-based): the first one scores for it.
UserId _first(int team) => UserId(_p((team - 1) * 6 + 1));

final class _Ids implements IdGenerator {
  int _next = 0;

  @override
  String newUuid() =>
      'bbbbbbbb-0000-4000-8000-${(++_next).toString().padLeft(12, '0')}';
}

final class _Clock implements Clock {
  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 20);
}

/// An approved team room of [teams] teams of six.
FriendDuel _running(int teams) {
  final created = FriendDuel.create(
    id: _duelId,
    groupId: const GroupId('11111111-1111-1111-1111-111111111111'),
    creatorId: UserId(_p(1)),
    name: 'Cup',
    size: teams * 6,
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

/// Team `t` scores `t` points a round (the highest team always wins) unless
/// [points] says otherwise; the rounds `1 .. settled` are settled and the
/// rounds `1 .. locked` are locked.
FriendDuelSheet _sheet(
  int teams, {
  required int settled,
  int? locked,
  int Function(int team, int round)? points,
  int Function(int team, int round)? exact,
}) => FriendDuelSheet(
  members: const <H2hMember>[],
  rounds: const <H2hRoundRef>[],
  lockedRounds: {for (var n = 1; n <= (locked ?? settled); n++) n},
  settledRounds: {for (var n = 1; n <= settled; n++) n},
  scores: [
    for (var round = 1; round <= settled; round++)
      for (var team = 1; team <= teams; team++)
        H2hRoundScore(
          userId: _first(team),
          round: round,
          points: points == null ? team : points(team, round),
          exactCount: exact == null ? 0 : exact(team, round),
          predictedCount: 3,
        ),
  ],
);

final class _Sheets implements FriendDuelSheetReader {
  FriendDuelSheet sheet = const FriendDuelSheet(
    members: <H2hMember>[],
    rounds: <H2hRoundRef>[],
    lockedRounds: <int>{},
    settledRounds: <int>{},
    scores: <H2hRoundScore>[],
  );

  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      Result.ok(sheet);

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

final class _Teams implements FriendDuelTeamStore {
  _Teams(this.rooms, this.count)
    : rosters = {
        for (var team = 1; team <= count; team++)
          _t(team): [
            for (var i = 1; i <= 6; i++) UserId(_p((team - 1) * 6 + i)),
          ],
      };

  final InMemoryFriendDuelStore rooms;
  final int count;
  final Map<FriendDuelTeamId, List<UserId>> rosters;
  FriendDuelTeamId? champion;

  /// Team `t` sits in seat `t - 1`.
  @override
  Future<Result<List<FriendDuelTeam>>> teamsOf(FriendDuelId duelId) async =>
      Result.ok([
        for (var team = 1; team <= count; team++)
          FriendDuelTeam.fromStored(
            id: _t(team),
            duelId: _duelId,
            leaderId: _first(team),
            name: 'Team $team',
            slot: team - 1,
            createdAt: DateTime.utc(2026, 12, 2),
          ),
      ]);

  @override
  Future<Result<Map<FriendDuelTeamId, List<UserId>>>> rostersOf(
    FriendDuelId duelId,
  ) async => Result.ok(rosters);

  @override
  Future<Result<FriendDuel>> finishTeamRoom({
    required FriendDuelId duelId,
    required FriendDuelTeamId champion,
  }) async {
    final finished = rooms.rooms.single.finish();
    if (finished is Err<FriendDuel>) {
      return Result.err(finished.error);
    }
    this.champion = champion;
    rooms.rooms[0] = (finished as Ok<FriendDuel>).value;
    return Result.ok(rooms.rooms.single);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

/// The ties as the adapter keeps them, with the guards of migration 0244 that
/// matter here: a stage is drawn once, a leg is settled once, a decision is
/// written once.
final class _Ties implements FriendDuelTieStore {
  final List<FriendDuelTie> stored = <FriendDuelTie>[];

  static const AppError _refused = AppError.invariant(
    'friend_duel.tie_refused',
    'The write breaks a rule of the tie tables',
  );

  int _index(FriendDuelTieId id) =>
      stored.indexWhere((tie) => tie.id.value == id.value);

  FriendDuelTie _with(
    FriendDuelTie tie, {
    List<FriendDuelTieLeg>? legs,
    FriendDuelTeamId? winner,
    FriendDuelTieDecidedBy? decidedBy,
  }) => FriendDuelTie(
    id: tie.id,
    stage: tie.stage,
    place: tie.place,
    firstTeamId: tie.firstTeamId,
    secondTeamId: tie.secondTeamId,
    winnerTeamId: winner ?? tie.winnerTeamId,
    decidedBy: decidedBy ?? tie.decidedBy,
    legs: legs ?? tie.legs,
  );

  @override
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId) async =>
      Result.ok(
        List<FriendDuelTie>.of(stored)..sort(
          (a, b) => a.stage != b.stage
              ? a.stage.compareTo(b.stage)
              : a.place.compareTo(b.place),
        ),
      );

  @override
  Future<Result<void>> addStage({
    required FriendDuelId duelId,
    required List<FriendDuelTie> ties,
    required DateTime at,
  }) async {
    if (ties.isEmpty || stored.any((tie) => tie.stage == ties.first.stage)) {
      return const Result.err(_refused);
    }
    stored.addAll(ties);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> addExtraTime({
    required FriendDuelTieId tieId,
    required int roundNo,
  }) async {
    final at = _index(tieId);
    if (at < 0 || stored[at].legs.length != 2) {
      return const Result.err(_refused);
    }
    stored[at] = _with(
      stored[at],
      legs: [
        ...stored[at].legs,
        FriendDuelTieLeg(legNo: 3, roundNo: roundNo, hostTeamId: null),
      ],
    );
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> settleLeg({
    required FriendDuelTieId tieId,
    required int legNo,
    required int firstPoints,
    required int secondPoints,
    required DateTime at,
  }) async {
    final index = _index(tieId);
    if (index < 0) {
      return const Result.err(_refused);
    }
    final legs = <FriendDuelTieLeg>[];
    var done = false;
    for (final leg in stored[index].legs) {
      if (leg.legNo != legNo) {
        legs.add(leg);
        continue;
      }
      if (leg.isSettled) {
        return const Result.err(_refused);
      }
      done = true;
      legs.add(
        FriendDuelTieLeg(
          legNo: leg.legNo,
          roundNo: leg.roundNo,
          hostTeamId: leg.hostTeamId,
          firstPoints: firstPoints,
          secondPoints: secondPoints,
        ),
      );
    }
    if (!done) {
      return const Result.err(_refused);
    }
    stored[index] = _with(stored[index], legs: legs);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> decideTie({
    required FriendDuelTieId tieId,
    required FriendDuelTeamId winner,
    required FriendDuelTieDecidedBy decidedBy,
    required DateTime at,
  }) async {
    final index = _index(tieId);
    if (index < 0 || stored[index].winnerTeamId != null) {
      return const Result.err(_refused);
    }
    stored[index] = _with(stored[index], winner: winner, decidedBy: decidedBy);
    return const Result.ok(null);
  }
}

final class _Months implements FriendDuelMonthReader {
  final Map<UserId, int> points = <UserId, int>{};
  final List<int> askedRounds = <int>[];

  @override
  Future<Result<Map<UserId, int>>> monthlyPointsOf({
    required FriendDuel duel,
    required List<UserId> players,
    required int roundNo,
  }) async {
    askedRounds.add(roundNo);
    return Result.ok({
      for (final player in players) player: points[player] ?? 0,
    });
  }
}

typedef _Harness = ({
  AdvanceFriendDuelKnockout useCase,
  InMemoryFriendDuelStore rooms,
  _Sheets sheets,
  _Teams teams,
  _Ties ties,
  _Months months,
});

_Harness _harness(int teams) {
  final rooms = InMemoryFriendDuelStore()..rooms.add(_running(teams));
  final sheets = _Sheets();
  final teamStore = _Teams(rooms, teams);
  final ties = _Ties();
  final months = _Months();
  return (
    useCase: AdvanceFriendDuelKnockout(
      store: rooms,
      sheets: sheets,
      teams: teamStore,
      ties: ties,
      months: months,
      clock: _Clock(),
      ids: _Ids(),
      random: Random(7),
    ),
    rooms: rooms,
    sheets: sheets,
    teams: teamStore,
    ties: ties,
    months: months,
  );
}

Future<FriendDuelKnockoutStep> _go(_Harness h) async {
  final result = await h.useCase(h.rooms.rooms.single);
  return (result as Ok<FriendDuelKnockoutStep>).value;
}

List<FriendDuelTie> _stage(_Harness h, int stage) => [
  for (final tie in h.ties.stored)
    if (tie.stage == stage) tie,
];

List<int> _rounds(FriendDuelTie tie) => [
  for (final leg in tie.legs) leg.roundNo,
];

Set<FriendDuelTeamId> _teamsOf(List<FriendDuelTie> ties) => {
  for (final tie in ties) ...[tie.firstTeamId, ?tie.secondTeamId],
};

/// Rounds 1 and 2 are level between team 1 and team 2 (4 points each over
/// the two legs), and so is the extra time in round 3.
int _level(int team, int round) => switch (round) {
  1 => team == 1 ? 3 : 1,
  2 => team == 1 ? 1 : 3,
  _ => 2,
};

final class _Switches implements OwnerSwitches {
  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => const Result.ok(true);
}

Future<FriendDuelAdvanceRun> _job(AdvanceFriendDuels job) async =>
    ((await job()) as Ok<FriendDuelAdvanceRun>).value;

void main() {
  // NKtlg04cb
  test('three teams: one tie and one bye', () async {
    final h = _harness(3);

    final step = await _go(h);

    expect(step.stagesDrawn, 1);
    expect(h.ties.stored, hasLength(2));
    expect(
      h.ties.stored.where((tie) => tie.secondTeamId == null),
      hasLength(1),
    );
  });

  test('three teams without the knockout are reported, never crowned by the '
      'round-robin', () async {
    final h = _harness(3);
    h.sheets.sheet = _sheet(3, settled: 3);
    final job = AdvanceFriendDuels(
      store: h.rooms,
      sheets: h.sheets,
      switches: _Switches(),
      teams: h.teams,
    );

    final run = await _job(job);

    expect(run.failures[_duelId]?.code, 'friend_duel.teams_unavailable');
    expect(h.rooms.rooms.single.status, FriendDuelStatus.running);
    expect(h.teams.champion, isNull);
  });

  // NKtlg04ca
  test('the job moves a team room through the knockout when it has '
      'one', () async {
    final h = _harness(2);
    final job = AdvanceFriendDuels(
      store: h.rooms,
      sheets: h.sheets,
      switches: _Switches(),
      knockout: h.useCase,
    );

    final first = await _job(job);
    expect(first.failures, isEmpty);
    expect(first.finalsStarted, 1);
    expect(first.finished, 0);

    h.sheets.sheet = _sheet(2, settled: 2);
    final second = await _job(job);
    expect(second.failures, isEmpty);
    expect(second.finalsStarted, 0);
    expect(second.finished, 1);
    expect(h.teams.champion, _t(2));
  });

  test('two teams: the first call draws the final and moves the room to it, '
      'the next one changes nothing', () async {
    final h = _harness(2);

    final step = await _go(h);

    expect(step.stagesDrawn, 1);
    expect(step.legsSettled, 0);
    expect(step.champion, isNull);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finalMatch);
    final tie = h.ties.stored.single;
    expect(tie.stage, 1);
    expect(_rounds(tie), [1, 2]);
    expect(tie.legs.every((leg) => !leg.isSettled), isTrue);

    final again = await _go(h);
    expect(again.stagesDrawn + again.legsSettled + again.tiesDecided, 0);
    expect(h.ties.stored, hasLength(1));
  });

  test('a round that is locked but not settled writes no points', () async {
    final h = _harness(2);
    await _go(h);
    h.sheets.sheet = _sheet(2, settled: 0, locked: 1);

    final step = await _go(h);

    expect(step.legsSettled, 0);
    expect(h.ties.stored.single.legs.every((leg) => !leg.isSettled), isTrue);
  });

  test('two settled legs decide the tie by their total and crown the '
      'team', () async {
    final h = _harness(2);
    await _go(h);
    h.sheets.sheet = _sheet(2, settled: 2);

    final step = await _go(h);

    expect(step.legsSettled, 2);
    expect(step.tiesDecided, 1);
    expect(step.champion, _t(2));
    final tie = h.ties.stored.single;
    expect(tie.decidedBy, FriendDuelTieDecidedBy.aggregate);
    expect(tie.winnerTeamId, _t(2));
    for (final leg in tie.legs) {
      expect(leg.firstPoints, tie.firstTeamId == _t(1) ? 1 : 2);
      expect(leg.secondPoints, tie.firstTeamId == _t(1) ? 2 : 1);
    }
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finished);
    expect(h.teams.champion, _t(2));
    expect(h.months.askedRounds, isEmpty);
  });

  test('level after two legs: an extra time in the first round that is not '
      'locked, and it decides', () async {
    final h = _harness(2);
    await _go(h);
    h.sheets.sheet = _sheet(2, settled: 2, points: _level);

    final level = await _go(h);

    expect(level.legsSettled, 2);
    expect(level.extraTimesAdded, 1);
    expect(level.tiesDecided, 0);
    expect(level.champion, isNull);
    final tie = h.ties.stored.single;
    expect(_rounds(tie), [1, 2, 3]);
    expect(tie.legs.last.hostTeamId, isNull);
    expect(tie.winnerTeamId, isNull);

    // The extra time: team 1 scores 5, team 2 scores 2.
    h.sheets.sheet = _sheet(
      2,
      settled: 3,
      points: (team, round) =>
          round == 3 ? (team == 1 ? 5 : 2) : _level(team, round),
    );
    final decided = await _go(h);

    expect(decided.legsSettled, 1);
    expect(decided.tiesDecided, 1);
    expect(decided.champion, _t(1));
    expect(h.ties.stored.single.decidedBy, FriendDuelTieDecidedBy.extraTime);
    expect(h.months.askedRounds, [3]);
  });

  test('an extra time is not added twice while it is unsettled', () async {
    final h = _harness(2);
    await _go(h);
    h.sheets.sheet = _sheet(2, settled: 2, points: _level);
    await _go(h);

    final again = await _go(h);

    expect(again.extraTimesAdded, 0);
    expect(_rounds(h.ties.stored.single), [1, 2, 3]);
  });

  group('still level after the extra time', () {
    Future<_Harness> played({
      int Function(int team, int round)? exact,
      void Function(_Harness h)? prepare,
    }) async {
      final h = _harness(2);
      prepare?.call(h);
      await _go(h);
      h.sheets.sheet = _sheet(2, settled: 2, points: _level);
      await _go(h);
      h.sheets.sheet = _sheet(2, settled: 3, points: _level, exact: exact);
      await _go(h);
      return h;
    }

    test('more exact scorelines win', () async {
      final h = await played(
        exact: (team, round) => team == 2 && round == 1 ? 2 : 0,
      );

      expect(h.ties.stored.single.decidedBy, FriendDuelTieDecidedBy.tiebreak);
      expect(h.ties.stored.single.winnerTeamId, _t(2));
      expect(h.teams.champion, _t(2));
    });

    test('then more points in the monthly ranking win', () async {
      final h = await played(
        prepare: (h) => h.months.points[UserId(_p(7))] = 10,
      );

      expect(h.ties.stored.single.decidedBy, FriendDuelTieDecidedBy.tiebreak);
      expect(h.teams.champion, _t(2));
    });

    test('then the lower seat wins', () async {
      final h = await played();

      expect(h.ties.stored.single.decidedBy, FriendDuelTieDecidedBy.tiebreak);
      expect(h.teams.champion, _t(1));
    });
  });

  test('four teams: the winners of stage 1 are drawn into stage 2, which '
      'starts at the first round that is not locked', () async {
    final h = _harness(4);

    await _go(h);
    expect(_stage(h, 1), hasLength(2));
    expect(h.ties.stored.every((tie) => _rounds(tie).join() == '12'), isTrue);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.running);

    // Rounds 1 and 2 are settled, and round 3 has already started to count.
    h.sheets.sheet = _sheet(4, settled: 2, locked: 3);
    final second = await _go(h);

    expect(second.legsSettled, 4);
    expect(second.tiesDecided, 2);
    expect(second.stagesDrawn, 1);
    // The higher team of each pair won its tie; the pairs are drawn.
    final winners = <FriendDuelTeamId>{};
    for (final tie in _stage(h, 1)) {
      final one = tie.firstTeamId;
      final other = tie.secondTeamId!;
      final higher = one.value.compareTo(other.value) > 0 ? one : other;
      expect(tie.winnerTeamId, higher);
      winners.add(higher);
    }
    final stage2 = _stage(h, 2).single;
    expect(winners, hasLength(2));
    expect(_teamsOf([stage2]), winners);
    expect(_rounds(stage2), [4, 5]);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finalMatch);

    h.sheets.sheet = _sheet(4, settled: 5);
    final last = await _go(h);

    expect(last.champion, _t(4));
    expect(h.teams.champion, _t(4));
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finished);
  });

  test('six teams: a stage of three winners gives one tie and a bye, and '
      'the room reaches its final in the third stage', () async {
    final h = _harness(6);
    await _go(h);
    expect(_stage(h, 1), hasLength(3));

    h.sheets.sheet = _sheet(6, settled: 2);
    await _go(h);
    final stage2 = _stage(h, 2);
    expect(stage2, hasLength(2));
    final bye = stage2.singleWhere((tie) => tie.secondTeamId == null);
    expect(bye.legs, isEmpty);
    expect(bye.winnerTeamId, bye.firstTeamId);
    expect(bye.decidedBy, FriendDuelTieDecidedBy.bye);
    final played = stage2.singleWhere((tie) => tie.secondTeamId != null);
    expect(_rounds(played), [3, 4]);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.running);

    h.sheets.sheet = _sheet(6, settled: 4);
    await _go(h);
    final stage3 = _stage(h, 3).single;
    expect(_rounds(stage3), [5, 6]);
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finalMatch);

    h.sheets.sheet = _sheet(6, settled: 6);
    final last = await _go(h);

    expect(last.champion, _t(6));
    expect(h.rooms.rooms.single.status, FriendDuelStatus.finished);
  });

  test('a room that is not a team room is refused', () async {
    final created = FriendDuel.create(
      id: _duelId,
      groupId: const GroupId('11111111-1111-1111-1111-111111111111'),
      creatorId: UserId(_p(1)),
      name: 'Cup',
      size: 10,
      createdAt: DateTime.utc(2026, 12, 1),
    );
    final h = _harness(2);

    final result = await h.useCase((created as Ok<FriendDuel>).value);

    expect(
      (result as Err<FriendDuelKnockoutStep>).error.code,
      'friend_duel.not_team_room',
    );
  });

  test('a room that is still gathering is refused', () async {
    final created = FriendDuel.create(
      id: _duelId,
      groupId: const GroupId('11111111-1111-1111-1111-111111111111'),
      creatorId: UserId(_p(1)),
      name: 'Cup',
      size: 12,
      createdAt: DateTime.utc(2026, 12, 1),
      mode: FriendDuelMode.teams,
      teamSize: 6,
    );
    final h = _harness(2);

    final result = await h.useCase((created as Ok<FriendDuel>).value);

    expect(
      (result as Err<FriendDuelKnockoutStep>).error.code,
      'friend_duel.not_running',
    );
  });

  test('a room whose players are not all on a team is reported', () async {
    final h = _harness(2);
    h.teams.rosters[_t(2)] = h.teams.rosters[_t(2)]!.sublist(1);

    final result = await h.useCase(h.rooms.rooms.single);

    expect(
      (result as Err<FriendDuelKnockoutStep>).error.code,
      'friend_duel.sheet_inconsistent',
    );
    expect(h.ties.stored, isEmpty);
  });
}
