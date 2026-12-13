import 'dart:async';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _season = SeasonId('aaaaaaaa-0000-0000-0000-000000000001');
const _other = SeasonId('aaaaaaaa-0000-0000-0000-000000000002');

final class _CountingRanks implements RankSnapshotReader {
  int calls = 0;
  Completer<void>? gate;
  Result<Map<String, int>> next = const Result.ok(<String, int>{'p1': 1});

  @override
  Future<Result<Map<String, int>>> latestRanks(SeasonId seasonId) async {
    calls++;
    final pending = gate;
    if (pending != null) {
      await pending.future;
    }
    return next;
  }
}

Map<String, int> _ranksOf(Result<Map<String, int>> result) =>
    (result as Ok<Map<String, int>>).value;

void main() {
  late DateTime clock;
  late _CountingRanks inner;
  late CachedRankSnapshotReader reader;

  setUp(() {
    clock = DateTime.utc(2026, 12, 14, 12);
    inner = _CountingRanks();
    reader = CachedRankSnapshotReader(inner, now: () => clock);
  });

  test('a repeat read inside the ttl is served from the cache', () async {
    await reader.latestRanks(_season);
    final again = await reader.latestRanks(_season);
    expect(_ranksOf(again), <String, int>{'p1': 1});
    expect(inner.calls, 1);
  });

  test('the snapshot is held 30 minutes, then read again', () async {
    await reader.latestRanks(_season);
    clock = clock.add(const Duration(minutes: 29, seconds: 59));
    await reader.latestRanks(_season);
    expect(inner.calls, 1);
    inner.next = const Result.ok(<String, int>{'p1': 2});
    clock = clock.add(const Duration(seconds: 1));
    final fresh = await reader.latestRanks(_season);
    expect(_ranksOf(fresh), <String, int>{'p1': 2});
    expect(inner.calls, 2);
  });

  test('each season is held on its own', () async {
    await reader.latestRanks(_season);
    await reader.latestRanks(_other);
    await reader.latestRanks(_season);
    expect(inner.calls, 2);
  });

  test('concurrent reads share one load', () async {
    inner.gate = Completer<void>();
    final first = reader.latestRanks(_season);
    final second = reader.latestRanks(_season);
    inner.gate!.complete();
    await Future.wait([first, second]);
    expect(inner.calls, 1);
  });

  test('a season with no capture yet is held too', () async {
    inner.next = const Result.ok(<String, int>{});
    await reader.latestRanks(_season);
    await reader.latestRanks(_season);
    expect(inner.calls, 1);
  });

  test('an error is returned and never held', () async {
    inner.next = const Result.err(AppError.transient('db.down', 'down'));
    final failed = await reader.latestRanks(_season);
    expect(failed, isA<Err<Map<String, int>>>());
    inner.next = const Result.ok(<String, int>{'p1': 3});
    final retried = await reader.latestRanks(_season);
    expect(_ranksOf(retried), <String, int>{'p1': 3});
    expect(inner.calls, 2);
  });

  test('a caller cannot change the shared map', () async {
    final first = _ranksOf(await reader.latestRanks(_season));
    expect(() => first['p2'] = 2, throwsUnsupportedError);
  });

  test('forget drops the held snapshot', () async {
    await reader.latestRanks(_season);
    reader.forget();
    await reader.latestRanks(_season);
    expect(inner.calls, 2);
  });

  test('a load begun before forget is neither kept nor joined', () async {
    inner.gate = Completer<void>();
    final before = reader.latestRanks(_season);
    reader.forget();
    final after = reader.latestRanks(_season);
    inner.gate!.complete();
    await Future.wait([before, after]);
    expect(inner.calls, 2);
  });
}
