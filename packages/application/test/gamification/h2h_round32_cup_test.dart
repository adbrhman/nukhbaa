/// NK446: January 2027 through the real cup job: seventeen groups, the first
/// sixteen play a bracket of thirty-two over five days.
library;

import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'h2h_fakes.dart';

final _january = DateTime.utc(2027);

H2hLeagueId _group(int g) => H2hLeagueId(
  '11111111-1111-4111-8111-0000000000${g.toString().padLeft(2, '0')}',
);

H2hRoundId _rid(int n) =>
    H2hRoundId('22222222-2222-4222-8222-${n.toString().padLeft(12, '0')}');

/// Player s (slot 0..3) of the group numbered g (1..17).
UserId _p(int g, int s) => userNo(g * 10 + s);

/// Kickoff of a cup day: 15:00 UTC (18:00 Riyadh).
DateTime _kick(int day) => DateTime.utc(2027, 1, day, 15);

final class _Cups implements H2hCupStore {
  final List<H2hCupEntry> entries = <H2hCupEntry>[];
  final List<H2hCupStage> stages = <H2hCupStage>[];
  final List<H2hCupTitle> titles = <H2hCupTitle>[];
  final Map<String, H2hCupStageFigures> figures =
      <String, H2hCupStageFigures>{};

  /// Settles [stage] with every home side winning.
  void settle(H2hCupStage stage) {
    figures[stage.id.value] = H2hCupStageFigures(
      fixtures: 8,
      settled: 8,
      sides: {
        for (final p in stage.pairs) ...{
          p.home: const H2hCupSide(points: 9, exact: 0, predicted: 8),
          p.away: const H2hCupSide(points: 3, exact: 0, predicted: 8),
        },
      },
    );
  }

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
    stages[i] = _replace(stages[i], lockedAt: DateTime.utc(2027, 1, 1));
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

/// January as stored: nine groups of the first division and eight of the
/// second (المجموعة 10 to 17); in every group slot 0 is first and slot 1
/// second.
final class _World {
  _World() {
    leagues.months[_january] = H2hMonthInfo(
      monthStart: _january,
      isPilot: false,
      seatedCount: 68,
    );
    leagues.drawn[_january] = [
      for (var g = 1; g <= 17; g++)
        H2hDrawnGroup(
          leagueId: _group(g),
          group: H2hDrawGroup(
            division: g <= 9 ? H2hDivision.first : H2hDivision.second,
            groupIndex: g <= 9 ? g - 1 : g - 10,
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
          monthStart: _january,
          number: n,
          day: DateTime.utc(2027, 1, n),
          fixtureCount: 8,
          approvedBy: null,
          lockedAt: DateTime.utc(2027, 1, n, 12),
        ),
      );
    }
    for (var g = 1; g <= 17; g++) {
      sheets.sheets[_group(g)] = H2hGroupSheet(
        members: [
          for (var s = 0; s < 4; s++)
            H2hMember(userId: _p(g, s), slot: s, joinedAt: _january),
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
        settledRounds: {for (var n = 1; n <= 19; n++) n},
        voidRounds: const {},
      );
    }
    for (var d = 20; d <= 30; d++) {
      roundStore.dayOf(DateTime.utc(2027, 1, d), 8, _kick(d));
    }
  }

  final leagues = FakeH2hLeagueStore();
  final roundStore = FakeH2hRoundStore();
  final sheets = FakeH2hSheetReader();
  final cups = _Cups();
  final controls = _Controls();
  final ids = SequenceIds();

  RunH2hCup get job => RunH2hCup(
    cups: cups,
    rounds: roundStore,
    leagues: leagues,
    sheets: sheets,
    idGenerator: ids,
    controls: controls,
    random: Random(3),
  );

  Future<void> run(DateTime now) async {
    final result = await job(now: now);
    expect(result, isA<Ok<H2hCupRun>>(), reason: '$result');
  }
}

void main() {
  test(
    'thirty-two qualifiers, five days, one title; group 17 stays out',
    () async {
      final w = _World();

      await w.run(DateTime.utc(2027, 1, 19, 21, 30));

      expect(w.cups.entries, hasLength(32));
      expect(
        {for (final e in w.cups.entries) e.groupNumber},
        {for (var g = 1; g <= 16; g++) g},
      );
      expect(w.cups.stages.single.pairs, hasLength(16));

      for (var day = 20; day <= 24; day++) {
        await w.run(DateTime.utc(2027, 1, day, 15, 30));
        w.cups.settle(w.cups.stages.last);
        await w.run(DateTime.utc(2027, 1, day, 21));
      }

      expect(
        [for (final s in w.cups.stages) s.step.round],
        [
          H2hCupRound.round32,
          H2hCupRound.round16,
          H2hCupRound.quarter,
          H2hCupRound.semi,
          H2hCupRound.finale,
        ],
      );
      expect([for (final s in w.cups.stages) s.step.cupDay], [1, 2, 3, 4, 5]);
      expect(w.cups.titles, hasLength(1));
      expect(w.cups.titles.single.how, 'final');
    },
  );
}
