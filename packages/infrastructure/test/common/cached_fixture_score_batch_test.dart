import 'dart:async';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _f1 = 'ffffffff-0000-0000-0000-000000000001';
const _f2 = 'ffffffff-0000-0000-0000-000000000002';
const _f3 = 'ffffffff-0000-0000-0000-000000000003';
const _p1 = 'bbbbbbbb-0000-0000-0000-000000000001';
const _p2 = 'bbbbbbbb-0000-0000-0000-000000000002';

const _down = Result<List<ParticipantFixtureScore>>.err(
  AppError.transient('db.down', 'down'),
);

ParticipantFixtureScore _row(String fixture, String participant) =>
    ParticipantFixtureScore.fromStored(
      fixture: FixtureRef(fixture),
      participantId: ParticipantId(participant),
      rulesetVersion: 1,
      result: FixtureScoreResult(
        fixture: FixtureRef(fixture),
        grade: FixtureScoreGrade.exactScoreline,
        points: 3,
      ),
    );

final class _Scores implements FixtureScoreRepository {
  final List<ParticipantFixtureScore> rows = <ParticipantFixtureScore>[
    _row(_f1, _p1),
    _row(_f1, _p2),
    _row(_f2, _p1),
  ];
  final List<List<String>> batches = <List<String>>[];
  int singleReads = 0;
  Result<List<ParticipantFixtureScore>>? failWith;
  Completer<void>? gate;

  @override
  Future<Result<List<ParticipantFixtureScore>>> listBySeasonFixtures(
    List<FixtureRef> fixtures,
  ) async {
    batches.add(<String>[for (final FixtureRef f in fixtures) f.value]..sort());
    final Completer<void>? held = gate;
    if (held != null) {
      await held.future;
    }
    final Result<List<ParticipantFixtureScore>>? failure = failWith;
    if (failure != null) {
      return failure;
    }
    final Set<String> wanted = <String>{for (final f in fixtures) f.value};
    return Result.ok(<ParticipantFixtureScore>[
      for (final ParticipantFixtureScore r in rows)
        if (wanted.contains(r.fixture.value)) r,
    ]);
  }

  @override
  Future<Result<List<ParticipantFixtureScore>>> listByFixture(
    FixtureRef fixture,
  ) async {
    singleReads++;
    return Result.ok(<ParticipantFixtureScore>[
      for (final ParticipantFixtureScore r in rows)
        if (r.fixture.value == fixture.value) r,
    ]);
  }

  @override
  Future<Result<void>> saveFixtureScores(
    List<ParticipantFixtureScore> scores,
  ) async => const Result.ok(null);
}

int _count(Result<List<ParticipantFixtureScore>> r) =>
    (r as Ok<List<ParticipantFixtureScore>>).value.length;

void main() {
  late DateTime clock;
  late _Scores inner;
  late CachedFixtureScoreRepository scores;
  const List<FixtureRef> both = <FixtureRef>[FixtureRef(_f2), FixtureRef(_f1)];

  setUp(() {
    clock = DateTime.utc(2026, 12, 11, 21);
    inner = _Scores();
    scores = CachedFixtureScoreRepository(inner, now: () => clock);
  });

  test('a repeated batch is answered from memory with every row', () async {
    expect(_count(await scores.listBySeasonFixtures(both)), 3);
    expect(_count(await scores.listBySeasonFixtures(both)), 3);
    expect(inner.batches, <List<String>>[
      <String>[_f1, _f2],
    ]);
  });

  test('only the fixtures not held are read, in one query', () async {
    await scores.listBySeasonFixtures(const <FixtureRef>[FixtureRef(_f1)]);
    final Result<List<ParticipantFixtureScore>> r = await scores
        .listBySeasonFixtures(const <FixtureRef>[
          FixtureRef(_f1),
          FixtureRef(_f2),
          FixtureRef(_f3),
        ]);
    expect(_count(r), 3);
    expect(inner.batches.last, <String>[_f2, _f3]);
    expect(inner.batches.length, 2);
  });

  test('a fixture with no score yet is held as empty too', () async {
    await scores.listBySeasonFixtures(const <FixtureRef>[FixtureRef(_f3)]);
    final Result<List<ParticipantFixtureScore>> again = await scores
        .listBySeasonFixtures(const <FixtureRef>[FixtureRef(_f3)]);
    expect(_count(again), 0);
    expect(inner.batches.length, 1);
  });

  test('a duplicated fixture in the request is returned once', () async {
    final Result<List<ParticipantFixtureScore>> r = await scores
        .listBySeasonFixtures(const <FixtureRef>[
          FixtureRef(_f2),
          FixtureRef(_f2),
        ]);
    expect(_count(r), 1);
  });

  test('a score write drops that fixture only', () async {
    await scores.listBySeasonFixtures(both);
    await scores.saveFixtureScores(<ParticipantFixtureScore>[_row(_f1, _p1)]);
    await scores.listBySeasonFixtures(both);
    expect(inner.batches.last, <String>[_f1]);
    expect(inner.batches.length, 2);
  });

  test('the batch and the single read share what they hold', () async {
    await scores.listBySeasonFixtures(both);
    await scores.listByFixture(const FixtureRef(_f1));
    expect(inner.singleReads, 0);
    await scores.listByFixture(const FixtureRef(_f3));
    await scores.listBySeasonFixtures(const <FixtureRef>[FixtureRef(_f3)]);
    expect(inner.batches.length, 1);
  });

  test('held rows expire after the ttl', () async {
    await scores.listBySeasonFixtures(both);
    clock = clock.add(const Duration(hours: 1));
    await scores.listBySeasonFixtures(both);
    expect(inner.batches.length, 2);
  });

  test('forget drops everything held', () async {
    await scores.listBySeasonFixtures(both);
    scores.forget();
    await scores.listBySeasonFixtures(both);
    expect(inner.batches.length, 2);
  });

  test('an error is returned and nothing is held', () async {
    inner.failWith = _down;
    final Result<List<ParticipantFixtureScore>> first = await scores
        .listBySeasonFixtures(both);
    expect(first, isA<Err<List<ParticipantFixtureScore>>>());
    inner.failWith = null;
    expect(_count(await scores.listBySeasonFixtures(both)), 3);
    expect(inner.batches.length, 2);
  });

  test('a load that ends after a write is not held', () async {
    inner.gate = Completer<void>();
    final Future<Result<List<ParticipantFixtureScore>>> pending = scores
        .listBySeasonFixtures(both);
    await scores.saveFixtureScores(<ParticipantFixtureScore>[_row(_f1, _p1)]);
    inner.gate!.complete();
    await pending;
    inner.gate = null;
    await scores.listBySeasonFixtures(both);
    expect(inner.batches.length, 2);
  });

  test('an empty request reads nothing', () async {
    final Result<List<ParticipantFixtureScore>> r = await scores
        .listBySeasonFixtures(const <FixtureRef>[]);
    expect(_count(r), 0);
    expect(inner.batches, isEmpty);
  });
}
