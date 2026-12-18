/// The viewer's own line of a duels league, through the real friends' board
/// and a fake server (NKfrc03): it names the league points, never a bare
/// `point` that could be the matches' points.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/widgets/friends_league_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

/// Noon in Riyadh on Wednesday 16 December 2026.
final DateTime _noon = DateTime.utc(2026, 12, 16, 9);

GroupDuelStandingRowDto _row(String id, int rank, int wins, int draws) =>
    GroupDuelStandingRowDto(
      userId: id,
      name: id,
      rank: rank,
      played: wins + draws,
      wins: wins,
      draws: draws,
      losses: 0,
      pointsFor: wins * 6 + draws * 3,
      leaguePoints: wins * 3 + draws,
    );

final class _Server {
  _Server(this.rows);

  final List<GroupDuelStandingRowDto> rows;

  Future<http.Response> handle(http.Request request) async {
    final String path = request.url.path;
    if (path == '/me/groups') {
      const String made = '2026-12-10T08:00:00.000Z';
      return okJsonObject(
        MyGroupsDto(
          groups: <MyGroupEntryDto>[
            MyGroupEntryDto(
              group: GroupDto(
                id: 'g-1',
                name: 'Office',
                ownerId: 'u-1',
                inviteCode: 'ABCD23EFGH',
                createdAt: made,
                memberCount: 12,
                system: 'duels',
              ),
              role: 'owner',
              joinedAt: made,
            ),
          ],
        ).toJson(),
      );
    }
    if (path == '/groups/g-1/duels') {
      return okJsonObject(
        const FriendDuelListDto(duels: <FriendDuelDto>[]).toJson(),
      );
    }
    if (path.startsWith('/groups/g-1/duels-day/')) {
      return http.Response(
        'null',
        200,
        headers: const {'content-type': 'application/json'},
      );
    }
    if (path == '/groups/g-1/duels-standings') {
      return okJsonObject(
        GroupDuelStandingsDto(
          cycleNo: 1,
          startsOn: '2026-12-08',
          daysInCycle: 4,
          settledDays: 1,
          isComplete: false,
          rows: rows,
        ).toJson(),
      );
    }
    return http.Response('not found', 404);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _pump(WidgetTester tester, _Server server) async {
  final harness = buildCurrentMonthFixturesHarness(server.handle);
  addTearDown(harness.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: harness.overrides,
      retry: (retryCount, error) => null,
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('ar'),
        theme: AppTheme.dark,
        home: Scaffold(
          body: FriendsLeagueBoard(
            seasonId: 's-1',
            keyPrefix: 'friends',
            myUserId: 'u-1',
            monthFirstDay: DateTime(2026, 12),
            monthLastDay: DateTime(2026, 12, 31),
            now: () => _noon,
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets('the line names league points, one and the gap of two', (
    tester,
  ) async {
    await _pump(
      tester,
      _Server(<GroupDuelStandingRowDto>[
        _row('u-3', 1, 2, 0),
        _row('u-4', 2, 1, 0),
        _row('u-1', 3, 0, 1),
        _row('u-5', 4, 0, 0),
      ]),
    );

    expect(
      _textOf(tester, 'friends.meStatus'),
      'مركزك 3 من 4 · نقطة دوري واحدة',
    );
    expect(
      _textOf(tester, 'friends.meStatus.detail'),
      'الفارق عن المركز 2: نقطتا دوري',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the leader line names league points too', (tester) async {
    await _pump(
      tester,
      _Server(<GroupDuelStandingRowDto>[
        _row('u-1', 1, 2, 0),
        _row('u-4', 2, 1, 0),
      ]),
    );

    expect(_textOf(tester, 'friends.meStatus'), 'أنت المتصدّر · 6 نقاط دوري');
    expect(tester.takeException(), isNull);
  });
}
