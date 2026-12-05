// NK419a_04
/// Script 419a: `weekBoardProvider` over the real `LeaderboardsApi`, served by
/// the leaderboards harness (only the socket is faked). The board is shown as
/// the server sent it; a refused week surfaces as a typed [AppError].
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/leaderboards/leaderboards_providers.dart';
import 'package:shared/shared.dart';

import '../../support/leaderboards_harness.dart';

const Map<String, Object?> _board = <String, Object?>{
  'schema_version': 1,
  'week': '2026-11-30',
  'starts_at': '2026-11-29T21:00:00.000Z',
  'ends_at': '2026-12-06T21:00:00.000Z',
  'is_over': false,
  'entries': <Object?>[
    <String, Object?>{
      'rank': 1,
      'user_id': 'u-1',
      'display_name': 'Ahmad',
      'points': 12,
      'exact_count': 3,
      'outcome_count': 2,
      'decided_count': 6,
      'fixtures_scored': 6,
    },
    <String, Object?>{
      'rank': 2,
      'user_id': 'u-2',
      'display_name': 'Sara',
      'points': 9,
      'exact_count': 2,
      'outcome_count': 2,
      'decided_count': 6,
      'fixtures_scored': 6,
    },
  ],
};

void main() {
  group('weekBoardProvider (GET /weeks/{week})', () {
    test('a Monday key -> the board as the server ranked it', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => okJsonObject(_board),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(
        weekBoardProvider('2026-11-30'),
        (_, _) {},
      );
      addTearDown(sub.close);

      final board = await harness.container.read(
        weekBoardProvider('2026-11-30').future,
      );

      expect(board.week, '2026-11-30');
      expect(board.isOver, isFalse);
      expect(board.entries.map((e) => e.userId), <String>['u-1', 'u-2']);
      expect(board.entries.first.rank, 1);
      expect(board.entries.first.points, 12);
      expect(harness.captured.single.request.method, 'GET');
      expect(harness.captured.single.request.url.path, '/weeks/2026-11-30');
      expect(
        harness.captured.single.request.headers['authorization'],
        'Bearer board-jwt',
      );
    });

    test('"current" asks the server for the week of the moment', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => okJsonObject(_board),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(
        weekBoardProvider('current'),
        (_, _) {},
      );
      addTearDown(sub.close);

      final board = await harness.container.read(
        weekBoardProvider('current').future,
      );

      expect(board.week, '2026-11-30');
      expect(harness.captured.single.request.url.path, '/weeks/current');
    });

    test('a week nobody scored in -> a legitimate empty board', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => okJsonObject(<String, Object?>{
          'schema_version': 1,
          'week': '2026-12-07',
          'starts_at': '2026-12-06T21:00:00.000Z',
          'ends_at': '2026-12-13T21:00:00.000Z',
          'is_over': false,
          'entries': <Object?>[],
        }),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(
        weekBoardProvider('2026-12-07'),
        (_, _) {},
      );
      addTearDown(sub.close);

      final board = await harness.container.read(
        weekBoardProvider('2026-12-07').future,
      );

      expect(board.entries, isEmpty);
    });

    test('a different week is a different read', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => okJsonObject(_board),
      );
      addTearDown(harness.dispose);

      final subA = harness.container.listen(
        weekBoardProvider('2026-11-23'),
        (_, _) {},
      );
      final subB = harness.container.listen(
        weekBoardProvider('2026-11-30'),
        (_, _) {},
      );
      addTearDown(subA.close);
      addTearDown(subB.close);

      await harness.container.read(weekBoardProvider('2026-11-23').future);
      await harness.container.read(weekBoardProvider('2026-11-30').future);

      expect(harness.captured.map((c) => c.request.url.path).toList(), <String>[
        '/weeks/2026-11-23',
        '/weeks/2026-11-30',
      ]);
    });

    test('a week not started (400 week.not_started) -> a typed validation '
        'error carrying the code', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => errorEnvelope(
          400,
          'week.not_started',
          'This week has not started.',
        ),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(
        weekBoardProvider('2027-01-04'),
        (_, _) {},
      );
      addTearDown(sub.close);

      await expectLater(
        harness.container.read(weekBoardProvider('2027-01-04').future),
        throwsA(
          isA<AppError>()
              .having((e) => e.kind, 'kind', ErrorKind.validation)
              .having((e) => e.code, 'code', 'week.not_started'),
        ),
      );
    });

    test('transport failure -> a typed transient error', () async {
      final harness = buildLeaderboardsHarness(
        (_) async => throw Exception('socket reset'),
      );
      addTearDown(harness.dispose);

      final sub = harness.container.listen(
        weekBoardProvider('current'),
        (_, _) {},
      );
      addTearDown(sub.close);

      await expectLater(
        harness.container.read(weekBoardProvider('current').future),
        throwsA(
          isA<AppError>().having((e) => e.kind, 'kind', ErrorKind.transient),
        ),
      );
    });
  });
}
