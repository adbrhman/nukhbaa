import 'dart:async';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _f1 = 'ffffffff-0000-0000-0000-000000000001';
const _f2 = 'ffffffff-0000-0000-0000-000000000002';

final class _CountingTotals implements FixtureTotalsReader {
  int calls = 0;
  Completer<void>? gate;
  Result<List<ParticipantFixtureTotals>> next = const Result.ok(
    <ParticipantFixtureTotals>[],
  );

  @override
  Future<Result<List<ParticipantFixtureTotals>>> totalsFor(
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
  late _CountingTotals inner;
  late CachedFixtureTotalsReader reader;

  setUp(() {
    clock = DateTime.utc(2026, 9, 16, 12);
    inner = _CountingTotals();
    reader = CachedFixtureTotalsReader(inner, now: () => clock);
  });

  test('a repeat read inside the ttl is served from the cache', () async {
    await reader.totalsFor(const [FixtureRef(_f1), FixtureRef(_f2)]);
    await reader.totalsFor(const [FixtureRef(_f2), FixtureRef(_f1)]);
    expect(inner.calls, 1);
  });

  test('the cache holds 10 minutes, then reads again (egr10)', () async {
    await reader.totalsFor(const [FixtureRef(_f1)]);
    clock = clock.add(const Duration(minutes: 9, seconds: 59));
    await reader.totalsFor(const [FixtureRef(_f1)]);
    expect(inner.calls, 1);
    clock = clock.add(const Duration(seconds: 1));
    await reader.totalsFor(const [FixtureRef(_f1)]);
    expect(inner.calls, 2);
  });

  test('forget drops the held sums', () async {
    await reader.totalsFor(const [FixtureRef(_f1)]);
    reader.forget();
    await reader.totalsFor(const [FixtureRef(_f1)]);
    expect(inner.calls, 2);
  });

  test('a load begun before forget is not kept', () async {
    inner.gate = Completer<void>();
    final before = reader.totalsFor(const [FixtureRef(_f1)]);
    reader.forget();
    inner.gate!.complete();
    await before;
    await reader.totalsFor(const [FixtureRef(_f1)]);
    expect(inner.calls, 2);
  });

  test('a read after forget does not join the older load', () async {
    inner.gate = Completer<void>();
    final before = reader.totalsFor(const [FixtureRef(_f1)]);
    reader.forget();
    final after = reader.totalsFor(const [FixtureRef(_f1)]);
    inner.gate!.complete();
    await Future.wait([before, after]);
    expect(inner.calls, 2);
  });

  test('different fixture sets are cached separately', () async {
    await reader.totalsFor(const [FixtureRef(_f1)]);
    await reader.totalsFor(const [FixtureRef(_f2)]);
    expect(inner.calls, 2);
  });

  test('failures are not cached', () async {
    inner.next = const Result.err(AppError.transient('db.down', 'down'));
    await reader.totalsFor(const [FixtureRef(_f1)]);
    inner.next = const Result.ok(<ParticipantFixtureTotals>[]);
    final second = await reader.totalsFor(const [FixtureRef(_f1)]);
    expect(inner.calls, 2);
    expect(second, isA<Ok<List<ParticipantFixtureTotals>>>());
  });
}
