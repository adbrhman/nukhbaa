/// NK440: nine elite groups through the real draw and cup job: sixteen
/// qualifiers (from February 2027; January is NK446's bracket of 32).
library;

import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'h2h_fakes.dart';

final _january = DateTime.utc(2027);

/// NK446: the first month of nine groups and a bracket of sixteen.
final _february = DateTime.utc(2027, 2);

H2hLeagueId _group(int g) =>
    H2hLeagueId('11111111-1111-4111-8111-00000000000$g');

H2hRoundId _rid(int n) =>
    H2hRoundId('22222222-2222-4222-8222-${n.toString().padLeft(12, '0')}');

/// Player s (slot 0..3) of elite group g (1..8).
UserId _p(int g, int s) => userNo(g * 10 + s);

/// Kickoff of a cup day: 15:00 UTC (18:00 Riyadh).
DateTime _kick(int day) => DateTime.utc(2027, 2, day, 15);

final class _Cups implements H2hCupStore {
  final List<H2hCupEntry> entries = <H2hCupEntry>[];
  final List<H2hCupStage> stages = <H2hCupStage>[];
  final List<H2hCupTitle> titles = <H2hCupTitle>[];
  final Map<String, H2hCupStageFigures> figures =
      <String, H2hCupStageFigures>{};

  @override
  Future<Result<H2hCupState>> stateOf(DateTime monthStart) async => Result.ok(
    H2hCupState(
      entries: List.of(entries),
      // As stagesSql reads them: day, then attempt.
      stages: List.of(stages)
        ..sort((a, b) {
          final byDay = a.day.compareTo(b.day);
          return byDay != 0 ? byDay : a.attempt.compareTo(b.attempt);
        }),
      titles: List.of(titles),
    ),
  );

  @override
  Future<Result<void>> enter(
    DateTime monthStart,
    List<H2hCupEntry> list,
  ) async {
    for (final e in list) {
      if (!entries.any((x) => x.userId == e.userId)) {
        entries.add(e);
      }
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> schedule({
    required H2hCupStageId id,
    required DateTime monthStart,
    required H2hCupStep step,
    required int attempt,
    required DateTime day,
    required int fixtureCount,
    required List<H2hCupPair> pairs,
  }) async {
    // The database's backstop (0190, 0228): a later day than every stage,
    // and never an earlier cup day after a later one.
    if (stages.any((s) => !day.isAfter(s.day) || s.step.cupDay > step.cupDay)) {
      return const Result.err(
        AppError.invariant('h2h.cup_refused', 'out of order'),
      );
    }
    stages.add(
      H2hCupStage(
        id: id,
        monthStart: monthStart,
        step: step,
        attempt: attempt,
        day: day,
        fixtureCount: fixtureCount,
        lockedAt: null,
        pairs: pairs,
        results: const [],
      ),
    );
    return const Result.ok(null);
  }

  H2hCupStage _replace(
    H2hCupStage s, {
    DateTime? lockedAt,
    List<H2hCupResult>? results,
  }) => H2hCupStage(
    id: s.id,
    monthStart: s.monthStart,
    step: s.step,
    attempt: s.attempt,
    day: s.day,
    fixtureCount: s.fixtureCount,
    lockedAt: lockedAt ?? s.lockedAt,
    pairs: s.pairs,
    results: results ?? s.results,
  );

  @override
  Future<Result<int>> lock({
    required H2hCupStageId stageId,
    required DateTime day,
  }) async {
    final i = stages.indexWhere((s) => s.id == stageId);
    stages[i] = _replace(stages[i], lockedAt: DateTime.utc(2027, 2, 1));
    return const Result.ok(8);
  }

  @override
  Future<Result<H2hCupStageFigures>> figuresOf(H2hCupStageId stageId) async =>
      Result.ok(
        figures[stageId.value] ??
            const H2hCupStageFigures(fixtures: 8, settled: 3, sides: {}),
      );

  @override
  Future<Result<void>> decide({
    required H2hCupStageId stageId,
    required List<H2hCupResult> results,
  }) async {
    final i = stages.indexWhere((s) => s.id == stageId);
    if (stages[i].results.isEmpty) {
      stages[i] = _replace(stages[i], results: results);
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> crown({
    required DateTime monthStart,
    required int place,
    required UserId? champion,
    required UserId? runnerUp,
    required String how,
  }) async {
    if (!titles.any((t) => t.place == place)) {
      titles.add(
        H2hCupTitle(
          place: place,
          champion: champion,
          runnerUp: runnerUp,
          how: how,
        ),
      );
    }
    return const Result.ok(null);
  }
}

final class _Controls implements H2hControlStore {
  bool autoApprove = true;

  @override
  Future<Result<H2hSettings>> settings() async => Result.ok(
    H2hSettings(autoApprove: autoApprove, leadHours: 24, minActiveDays: 5),
  );

  @override
  Future<Result<Set<DateTime>>> excludedDays({
    required DateTime from,
    required DateTime through,
  }) async => const Result.ok(<DateTime>{});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// February drawn in nine elite groups of four; 19 rounds approved, locked
/// and [judged] of them judged; in every group slot 0 is first, slot 1
/// second, slot 2 third and slot 3 fourth.
final class _World {
  _World({int judged = 19}) {
    leagues.months[_february] = H2hMonthInfo(
      monthStart: _february,
      isPilot: false,
      seatedCount: 36,
    );
    leagues.drawn[_february] = [
      for (var g = 1; g <= 9; g++)
        H2hDrawnGroup(
          leagueId: _group(g),
          group: H2hDrawGroup(
            division: H2hDivision.first,
            groupIndex: g - 1,
            seats: [
              for (var s = 0; s < 4; s++)
                H2hDrawSeat(userId: _p(g, s), slot: s),
            ],
          ),
        ),
    ];
    for (var n = 1; n <= 19; n++) {
      roundStore.addRound(
        H2hRound(
          id: _rid(n),
          monthStart: _february,
          number: n,
          day: DateTime.utc(2027, 2, n),
          fixtureCount: 8,
          approvedBy: null,
          lockedAt: DateTime.utc(2027, 2, n, 12),
        ),
      );
    }
    for (var g = 1; g <= 9; g++) {
      sheets.sheets[_group(g)] = H2hGroupSheet(
        members: [
          for (var s = 0; s < 4; s++)
            H2hMember(userId: _p(g, s), slot: s, joinedAt: _february),
        ],
        scores: [
          for (var n = 1; n <= 19; n++)
            for (var s = 0; s < 4; s++)
              H2hRoundScore(
                userId: _p(g, s),
                round: n,
                points: 10 - 2 * s,
                exactCount: s == 0 ? 1 : 0,
                predictedCount: 8,
              ),
        ],
        settledRounds: {for (var n = 1; n <= judged; n++) n},
        voidRounds: const {},
      );
    }
    for (var d = 20; d <= 30; d++) {
      roundStore.dayOf(DateTime.utc(2027, 2, d), 8, _kick(d));
    }
  }

  final leagues = FakeH2hLeagueStore();
  final roundStore = FakeH2hRoundStore();
  final sheets = FakeH2hSheetReader();
  final cups = _Cups();
  final controls = _Controls();
  final ids = SequenceIds();
  final List<H2hCupRun> runs = <H2hCupRun>[];

  RunH2hCup get job => RunH2hCup(
    cups: cups,
    rounds: roundStore,
    leagues: leagues,
    sheets: sheets,
    idGenerator: ids,
    controls: controls,
    random: Random(3),
  );

  Future<H2hCupRun> run(DateTime now) async {
    final result = await job(now: now);
    expect(result, isA<Ok<H2hCupRun>>(), reason: '$result');
    final did = (result as Ok<H2hCupRun>).value;
    runs.add(did);
    return did;
  }
}

void main() {
  test(
    'the January draw opens nine groups of twenty, the rest below',
    () async {
      final leagues = FakeH2hLeagueStore();

      await DrawH2hMonth.drawInto(
        leagues: leagues,
        ids: SequenceIds(),
        monthStart: _january,
        isPilot: false,
        order: [for (var i = 0; i < 205; i++) userNo(1000 + i)],
      );

      final drawn = leagues.drawn[_january]!;
      expect([
        for (final d in drawn)
          if (d.group.division == H2hDivision.first) d.group.seats.length,
      ], List<int>.filled(9, 20));
      expect(
        [
          for (final d in drawn)
            if (d.group.division != H2hDivision.first) d.group.seats.length,
        ],
        [20, 5],
      );
    },
  );

  test('nine groups: nine firsts and seven seconds, eight pairs', () async {
    final w = _World();

    final run = await w.run(DateTime.utc(2027, 2, 19, 21, 30));

    expect(run.entered, 16);
    expect(w.cups.entries.where((e) => e.place == 1), hasLength(9));
    expect(w.cups.entries.where((e) => e.place == 2), hasLength(7));
    final pairs = w.cups.stages.single.pairs;
    expect(pairs, hasLength(8));
    expect({
      for (final p in pairs) ...[p.home, p.away],
    }, hasLength(16));
  });
}
