// NK420a_02
/// Script 420a: `weekChampionsProvider` over the real `LeaderboardsApi`,
/// served by the leaderboards harness (only the socket is faked), and
/// `celebratingWeekChampion`, the window the server's `celebrate_until` sets.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/leaderboards/week_champions_providers.dart';
import 'package:shared/shared.dart';

import '../../support/leaderboards_harness.dart';

WeekChampionDto _champion({
  String week = '2026-11-23',
  String userId = 'u-1',
  String until = '2026-11-30T21:00:00.000Z',
}) => WeekChampionDto(
  week: week,
  userId: userId,
  displayName: 'Ahmad',
  points: 30,
  exactCount: 10,
  decidedCount: 20,
  crownedAt: '2026-11-30T05:00:00.000Z',
  celebrateUntil: until,
);

WeekChampionsDto _list(List<WeekChampionDto> champions) =>
    WeekChampionsDto(champions: champions);

const Map<String, Object?> _wire = <String, Object?>{
  'schema_version': 1,
  'champions': <Object?>[
    <String, Object?>{
      'week': '2026-11-23',
      'user_id': 'u-1',
      'display_name': 'Ahmad',
      'points': 30,
      'exact_count': 10,
      'decided_count': 20,
      'crowned_at': '2026-11-30T05:00:00.000Z',
      'celebrate_until': '2026-11-30T21:00:00.000Z',
    },
  ],
  'podium': <Object?>[
    <String, Object?>{
      'week': '2026-11-23',
      'place': 2,
      'user_id': 'u-2',
      'display_name': 'Sara',
      'points': 24,
      'exact_count': 8,
      'decided_count': 20,
    },
  ],
};

void main() {
  group('celebratingWeekChampion', () {
    final DateTime inside = DateTime.utc(2026, 11, 30, 20, 59, 59);

    test('nothing loaded yet -> no celebration', () {
      expect(celebratingWeekChampion(null, inside), isNull);
    });

    test('no crowned week -> no celebration', () {
      expect(celebratingWeekChampion(_list(const []), inside), isNull);
    });

    test('before celebrate_until -> the champion of that week', () {
      final WeekChampionDto? champion = celebratingWeekChampion(
        _list(<WeekChampionDto>[_champion()]),
        inside,
      );

      expect(champion?.userId, 'u-1');
      expect(champion?.week, '2026-11-23');
    });

    test('exactly at celebrate_until -> over', () {
      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[_champion()]),
          DateTime.utc(2026, 11, 30, 21),
        ),
        isNull,
      );
    });

    test('after celebrate_until -> over', () {
      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[_champion()]),
          DateTime.utc(2026, 12, 1),
        ),
        isNull,
      );
    });

    test('an unreadable end -> no celebration, not an error', () {
      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[_champion(until: ''), _champion(until: 'x')]),
          inside,
        ),
        isNull,
      );
    });

    test('the instant counts, whatever zone it is written in', () {
      // 23:30 in Riyadh is 20:30 UTC: still inside the day.
      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[_champion()]),
          DateTime.parse('2026-11-30T23:30:00+03:00'),
        ),
        isNotNull,
      );
      // 00:30 in Riyadh the next day is 21:30 UTC: over.
      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[_champion()]),
          DateTime.parse('2026-12-01T00:30:00+03:00'),
        ),
        isNull,
      );
    });

    test('two weeks still inside -> the newest Monday, in any order', () {
      final WeekChampionDto older = _champion(
        week: '2026-11-16',
        userId: 'u-old',
        until: '2026-12-01T21:00:00.000Z',
      );
      final WeekChampionDto newer = _champion(
        week: '2026-11-23',
        userId: 'u-new',
        until: '2026-12-01T21:00:00.000Z',
      );

      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[newer, older]),
          inside,
        )?.userId,
        'u-new',
      );
      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[older, newer]),
          inside,
        )?.userId,
        'u-new',
      );
    });

    test('an old week whose day is over is skipped for one still inside', () {
      final WeekChampionDto over = _champion(
        week: '2026-11-30',
        userId: 'u-over',
        until: '2026-11-30T20:00:00.000Z',
      );
      final WeekChampionDto running = _champion(userId: 'u-running');

      expect(
        celebratingWeekChampion(
          _list(<WeekChampionDto>[over, running]),
          inside,
        )?.userId,
        'u-running',
      );
    });
  });

  group('weekChampionsProvider (GET /weeks)', () {
    test('reads the champions with their podium', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => okJsonObject(_wire),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(weekChampionsProvider, (_, _) {});
      addTearDown(sub.close);

      final list = await harness.container.read(weekChampionsProvider.future);

      expect(list.champions.single.userId, 'u-1');
      expect(list.podiumOf('2026-11-23').single.place, 2);
      expect(list.podiumOf('2026-11-23').single.displayName, 'Sara');
      expect(
        celebratingWeekChampion(list, DateTime.utc(2026, 11, 30, 20))?.userId,
        'u-1',
      );
      expect(harness.captured.single.request.method, 'GET');
      expect(harness.captured.single.request.url.path, '/weeks');
      expect(
        harness.captured.single.request.headers['authorization'],
        'Bearer board-jwt',
      );
    });

    test('a pull to refresh (invalidate) reads the list again', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => okJsonObject(_wire),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(weekChampionsProvider, (_, _) {});
      addTearDown(sub.close);

      await harness.container.read(weekChampionsProvider.future);
      harness.container.invalidate(weekChampionsProvider);
      await harness.container.read(weekChampionsProvider.future);

      expect(harness.captured.map((c) => c.request.url.path).toList(), <String>[
        '/weeks',
        '/weeks',
      ]);
    });

    test('transport failure -> a typed transient error', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => throw Exception('socket reset'),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(weekChampionsProvider, (_, _) {});
      addTearDown(sub.close);

      await expectLater(
        harness.container.read(weekChampionsProvider.future),
        throwsA(
          isA<AppError>().having((e) => e.kind, 'kind', ErrorKind.transient),
        ),
      );
    });
  });
}
