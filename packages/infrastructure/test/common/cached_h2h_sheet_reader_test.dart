import 'dart:async';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _league1 = H2hLeagueId('11111111-0000-0000-0000-000000000001');
const _league2 = H2hLeagueId('11111111-0000-0000-0000-000000000002');

const _down = Result<H2hGroupSheet>.err(AppError.transient('db.down', 'down'));

const _sheet = H2hGroupSheet(
  members: <H2hMember>[],
  scores: <H2hRoundScore>[],
  settledRounds: <int>{},
  voidRounds: <int>{},
);

H2hRound _round(int number, {DateTime? lockedAt}) => H2hRound(
  id: H2hRoundId('22222222-0000-0000-0000-00000000000$number'),
  monthStart: DateTime.utc(2026, 12),
  number: number,
  day: DateTime.utc(2026, 12, number),
  fixtureCount: 3,
  approvedBy: null,
  lockedAt: lockedAt,
);

final class _CountingReader implements H2hSheetReader, H2hOutcomeReader {
  int sheetReads = 0;
  int outcomeReads = 0;
  int activeReads = 0;
  Result<H2hGroupSheet> next = const Result.ok(_sheet);
  Completer<void>? gate;

  @override
  Future<Result<H2hGroupSheet>> sheetOf({
    required H2hLeagueId leagueId,
    required List<H2hRound> rounds,
  }) async {
    sheetReads++;
    final Completer<void>? held = gate;
    if (held != null) {
      await held.future;
    }
    return next;
  }

  @override
  Future<Result<Map<UserId, int>>> activeDaysOf(DateTime monthStart) async {
    activeReads++;
    return const Result.ok(<UserId, int>{});
  }

  @override
  Future<Result<Map<UserId, int>>> outcomesOf(DateTime monthStart) async {
    outcomeReads++;
    return const Result.ok(<UserId, int>{});
  }
}

void main() {
  late DateTime clock;
  late _CountingReader inner;
  late CachedH2hSheetReader cache;

  setUp(() {
    clock = DateTime.utc(2026, 12, 11, 20);
    inner = _CountingReader();
    cache = CachedH2hSheetReader(
      sheets: inner,
      outcomes: inner,
      now: () => clock,
    );
  });

  Future<Result<H2hGroupSheet>> read({
    H2hLeagueId league = _league1,
    List<H2hRound>? rounds,
  }) => cache.sheetOf(
    leagueId: league,
    rounds: rounds ?? <H2hRound>[_round(1), _round(2)],
  );

  test('holds a sheet for 60 seconds, then reads again', () async {
    await read();
    await read();
    expect(inner.sheetReads, 1);
    clock = clock.add(const Duration(seconds: 59));
    await read();
    expect(inner.sheetReads, 1);
    clock = clock.add(const Duration(seconds: 2));
    await read();
    expect(inner.sheetReads, 2);
  });

  test('another league or another list of rounds is another entry', () async {
    await read();
    await read(league: _league2);
    await read(rounds: <H2hRound>[_round(1)]);
    expect(inner.sheetReads, 3);
  });

  test('a round that got locked is read again', () async {
    await read(rounds: <H2hRound>[_round(1)]);
    await read(
      rounds: <H2hRound>[_round(1, lockedAt: DateTime.utc(2026, 12, 11, 20))],
    );
    expect(inner.sheetReads, 2);
  });

  test('forget drops every held sheet', () async {
    await read();
    await read(league: _league2);
    cache.forget();
    await read();
    await read(league: _league2);
    expect(inner.sheetReads, 4);
  });

  test('concurrent identical reads share one read', () async {
    inner.gate = Completer<void>();
    final Future<Result<H2hGroupSheet>> a = read();
    final Future<Result<H2hGroupSheet>> b = read();
    inner.gate!.complete();
    await Future.wait(<Future<Result<H2hGroupSheet>>>[a, b]);
    expect(inner.sheetReads, 1);
  });

  test('a read that finishes after forget is not kept', () async {
    inner.gate = Completer<void>();
    final Future<Result<H2hGroupSheet>> pending = read();
    cache.forget();
    inner.gate!.complete();
    await pending;
    inner.gate = null;
    await read();
    expect(inner.sheetReads, 2);
  });

  test('an error is returned and never held', () async {
    inner.next = _down;
    final Result<H2hGroupSheet> first = await read();
    expect(first, isA<Err<H2hGroupSheet>>());
    inner.next = const Result.ok(_sheet);
    final Result<H2hGroupSheet> second = await read();
    expect(second, isA<Ok<H2hGroupSheet>>());
    expect(inner.sheetReads, 2);
  });

  test('outcomes and active days pass straight through', () async {
    await cache.outcomesOf(DateTime.utc(2026, 12));
    await cache.outcomesOf(DateTime.utc(2026, 12));
    await cache.activeDaysOf(DateTime.utc(2026, 12));
    expect(inner.outcomeReads, 2);
    expect(inner.activeReads, 1);
  });
}
