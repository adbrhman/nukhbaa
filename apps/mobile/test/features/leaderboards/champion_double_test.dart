/// The double (NKdbl01): the month's champion who also won that month's
/// Elite Cup. Through the real leaderboard tab, the real `LeaderboardsApi`,
/// `GET /champions` and `GET /cup-champions`, with only the socket faked.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/features/fixture_prediction/current_month_fixtures_providers.dart';
import 'package:mobile/features/leaderboards/leaderboards_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/leaderboards_harness.dart';

const String _double = 'بطل الثنائية · سبتمبر 2026';
const String _doubleLine = 'بطل الشهر وكأس النخبة';
const String _month = 'بطل شهر سبتمبر 2026';
const String _monthLine = 'بطل سبتمبر';

const ActiveSeasonDto _october = ActiveSeasonDto(
  competitionId: 'c-1',
  competitionName: 'Monthly',
  seasonId: 's-10',
  seasonLabel: '10/2026',
  startAt: '2026-09-30T21:00:00Z',
  endAt: '2026-10-31T21:00:00Z',
);

Map<String, Object?> _cup({
  String userId = 'u-1',
  String monthStart = '2026-09-01',
  int place = 1,
}) => <String, Object?>{
  'month_start': monthStart,
  'place': place,
  'how': 'final',
  'user_id': userId,
  'display_name': 'Ahmad',
};

/// [cup] null: the cup read fails.
LeaderboardsHarness _harness(List<Map<String, Object?>>? cup) {
  final DateTime now = DateTime.now().toUtc();
  return buildLeaderboardsHarness((http.Request request) async {
    final String path = request.url.path;
    if (path == '/champions') {
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'champions': <Map<String, Object?>>[
          <String, Object?>{
            'season_id': 's-9',
            'season_label': '09/2026',
            'user_id': 'u-1',
            'display_name': 'Ahmad',
            'points': 126,
            'exact_count': 21,
            'decided_count': 210,
            'crowned_at': now
                .subtract(const Duration(hours: 1))
                .toIso8601String(),
            'celebrate_until': now
                .add(const Duration(hours: 47))
                .toIso8601String(),
          },
        ],
        'podium': <Map<String, Object?>>[],
      });
    }
    if (path == '/cup-champions' && cup != null) {
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'champions': cup,
      });
    }
    if (path == '/seasons/s-10/fixture-leaderboard') {
      return okJsonObject(
        const FixtureLeaderboardDto(
          seasonId: 's-10',
          entries: <FixtureLeaderboardEntryDto>[],
        ).toJson(),
      );
    }
    return http.Response('not found', 404);
  });
}

Future<LeaderboardsHarness> _open(
  WidgetTester tester,
  List<Map<String, Object?>>? cup, {
  String viewer = 'u-me',
}) async {
  final LeaderboardsHarness harness = _harness(cup);
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        activeSeasonsProvider.overrideWith(
          (ref) async => const <ActiveSeasonDto>[_october],
        ),
        currentMonthFixturesProvider.overrideWith(
          (ref) => Completer<List<CurrentMonthFixtureItemDto>>().future,
        ),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: LeaderboardsScreen(userId: viewer),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return harness;
}

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

void main() {
  testWidgets('one player with both titles is named the double', (
    tester,
  ) async {
    final LeaderboardsHarness harness = await _open(
      tester,
      <Map<String, Object?>>[_cup()],
      viewer: 'u-1',
    );

    expect(
      harness.captured.map((c) => c.request.url.path),
      contains('/cup-champions'),
    );
    expect(_text(tester, 'leaderboards.champion.title'), _double);
    expect(_text(tester, 'leaderboards.champion.line.u-1'), _doubleLine);
    expect(find.text(_monthLine), findsNothing);

    await tester.tap(find.byKey(const Key('leaderboards.champion.share.u-1')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'championShare.title'), _double);
    expect(_text(tester, 'championShare.line.u-1'), _doubleLine);
  });

  testWidgets('the folded strip names the double too', (tester) async {
    await _open(tester, <Map<String, Object?>>[_cup()]);

    await tester.tap(find.byKey(const Key('leaderboards.champion.toggle')));
    await tester.pumpAndSettle();

    expect(_text(tester, 'leaderboards.champion.title'), '$_double: Ahmad');
  });

  final Map<String, List<Map<String, Object?>>?>
  single = <String, List<Map<String, Object?>>?>{
    'another player won the cup': <Map<String, Object?>>[_cup(userId: 'u-2')],
    'the cup is another month\'s': <Map<String, Object?>>[
      _cup(monthStart: '2026-08-01'),
    ],
    'the title is the second path\'s': <Map<String, Object?>>[_cup(place: 2)],
    'the cup read fails': null,
  };

  for (final MapEntry<String, List<Map<String, Object?>>?> entry
      in single.entries) {
    testWidgets('the month alone when ${entry.key}', (tester) async {
      await _open(tester, entry.value);

      expect(_text(tester, 'leaderboards.champion.title'), _month);
      expect(_text(tester, 'leaderboards.champion.line.u-1'), _monthLine);
      expect(find.text(_doubleLine), findsNothing);
    });
  }
}
