import 'dart:async';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _f1 = 'c4150000-0000-4000-8000-000000000001';
const _f2 = 'c4150000-0000-4000-8000-000000000002';
const _ahmad = UserId('00000000-0000-4000-8415-000000000001');
const _ahmadDec = ParticipantId('00000000-0000-4000-8615-000000000001');

/// The week of Monday 30 November 2026, opened at 21:00 UTC.
final DateTime _from = DateTime.utc(2026, 11, 30, 21);
final DateTime _to = DateTime.utc(2026, 12, 7, 21);

final class _CountingFixtures implements WeekFixtureReader {
  int calls = 0;
  Completer<void>? gate;
  Result<List<FixtureRef>> next = const Result.ok(<FixtureRef>[
    FixtureRef(_f1),
  ]);

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    calls++;
    final pending = gate;
    if (pending != null) {
      await pending.future;
    }
    return next;
  }
}

WeekPlayerTotals _line(int points) =>
    (WeekPlayerTotals.of(
              userId: _ahmad,
              participantId: _ahmadDec,
              totalPoints: points,
              fixturesScored: 1,
              exactCount: 1,
              decidedCount: 1,
            )
            as Ok<WeekPlayerTotals>)
        .value;

final class _CountingTotals implements WeekTotalsReader {
  int calls = 0;
  Completer<void>? gate;
  Result<List<WeekPlayerTotals>> next = const Result.ok(<WeekPlayerTotals>[]);

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async {
    calls++;
    final pending = gate;
    if (pending != null) {
      await pending.future;
    }
    return next;
  }
}

void main() {
  late DateTime clock;

  setUp(() {
    clock = DateTime.utc(2026, 12, 2, 12);
  });

  group('CachedWeekFixtureReader', () {
    late _CountingFixtures inner;
    late CachedWeekFixtureReader reader;

    setUp(() {
      inner = _CountingFixtures();
      reader = CachedWeekFixtureReader(inner, now: () => clock);
    });

    test(
      'a repeat read of one span inside the ttl is served from the cache',
      () async {
        final first = await reader.fixturesBetween(fromAt: _from, toAt: _to);
        final second = await reader.fixturesBetween(fromAt: _from, toAt: _to);

        expect(inner.calls, 1);
        expect(
          (second as Ok<List<FixtureRef>>).value,
          (first as Ok<List<FixtureRef>>).value,
        );
      },
    );

    test('the same instants in another zone share one entry', () async {
      await reader.fixturesBetween(fromAt: _from, toAt: _to);
      await reader.fixturesBetween(
        fromAt: _from.toLocal(),
        toAt: _to.toLocal(),
      );

      expect(inner.calls, 1);
    });

    test('the cache expires after the ttl', () async {
      await reader.fixturesBetween(fromAt: _from, toAt: _to);
      clock = clock.add(const Duration(seconds: 60));
      await reader.fixturesBetween(fromAt: _from, toAt: _to);

      expect(inner.calls, 2);
    });

    test('different spans are cached separately', () async {
      await reader.fixturesBetween(fromAt: _from, toAt: _to);
      await reader.fixturesBetween(
        fromAt: _from.subtract(const Duration(days: 7)),
        toAt: _from,
      );

      expect(inner.calls, 2);
    });

    test('failures are not cached', () async {
      inner.next = const Result.err(AppError.transient('db.down', 'down'));
      await reader.fixturesBetween(fromAt: _from, toAt: _to);
      inner.next = const Result.ok(<FixtureRef>[FixtureRef(_f2)]);

      final second = await reader.fixturesBetween(fromAt: _from, toAt: _to);

      expect(inner.calls, 2);
      expect(second, isA<Ok<List<FixtureRef>>>());
    });

    test('reads that arrive while one is loading share that load', () async {
      inner.gate = Completer<void>();

      final first = reader.fixturesBetween(fromAt: _from, toAt: _to);
      final second = reader.fixturesBetween(fromAt: _from, toAt: _to);
      inner.gate!.complete();
      await Future.wait([first, second]);

      expect(inner.calls, 1);
    });
  });

  group('CachedWeekTotalsReader', () {
    late _CountingTotals inner;
    late CachedWeekTotalsReader reader;

    setUp(() {
      inner = _CountingTotals();
      reader = CachedWeekTotalsReader(inner, now: () => clock);
    });

    test('a repeat read inside the ttl is served from the cache', () async {
      inner.next = Result.ok([_line(9)]);

      await reader.totalsByUser(const [FixtureRef(_f1), FixtureRef(_f2)]);
      final second = await reader.totalsByUser(const [
        FixtureRef(_f2),
        FixtureRef(_f1),
      ]);

      // The order of the fixtures is not part of the question.
      expect(inner.calls, 1);
      expect(
        (second as Ok<List<WeekPlayerTotals>>).value.single.totalPoints,
        9,
      );
    });

    test('the cache holds 10 minutes, then reads again (egr10)', () async {
      await reader.totalsByUser(const [FixtureRef(_f1)]);
      clock = clock.add(const Duration(minutes: 9, seconds: 59));
      await reader.totalsByUser(const [FixtureRef(_f1)]);
      expect(inner.calls, 1);
      clock = clock.add(const Duration(seconds: 1));
      await reader.totalsByUser(const [FixtureRef(_f1)]);

      expect(inner.calls, 2);
    });

    test('forget drops the sums, the load still running too', () async {
      inner.gate = Completer<void>();
      final before = reader.totalsByUser(const [FixtureRef(_f1)]);
      reader.forget();
      inner.gate!.complete();
      await before;
      await reader.totalsByUser(const [FixtureRef(_f1)]);

      expect(inner.calls, 2);
    });

    test('different fixture sets are cached separately', () async {
      await reader.totalsByUser(const [FixtureRef(_f1)]);
      await reader.totalsByUser(const [FixtureRef(_f2)]);

      expect(inner.calls, 2);
    });

    test('failures are not cached', () async {
      inner.next = const Result.err(AppError.transient('db.down', 'down'));
      await reader.totalsByUser(const [FixtureRef(_f1)]);
      inner.next = Result.ok([_line(4)]);

      final second = await reader.totalsByUser(const [FixtureRef(_f1)]);

      expect(inner.calls, 2);
      expect(second, isA<Ok<List<WeekPlayerTotals>>>());
    });

    test('reads that arrive while one is loading share that load', () async {
      inner.gate = Completer<void>();

      final first = reader.totalsByUser(const [FixtureRef(_f1)]);
      final second = reader.totalsByUser(const [FixtureRef(_f1)]);
      inner.gate!.complete();
      await Future.wait([first, second]);

      expect(inner.calls, 1);
    });
  });
}
