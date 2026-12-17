/// A duels league opens on today's opponent (fr01).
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

final class _Server {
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
      return okJsonObject(
        const GroupDuelDayDto(
          cycleNo: 1,
          rosterSize: 2,
          day: '2026-12-16',
          status: GroupDuelDayDto.statusUpcoming,
          duels: <GroupDuelDayPairDto>[
            GroupDuelDayPairDto(
              first: 'u-1',
              firstName: 'Me',
              firstPoints: 0,
              second: 'u-2',
              secondName: 'Friend',
              secondPoints: 0,
              result: GroupDuelDayPairDto.resultDraw,
            ),
          ],
        ).toJson(),
      );
    }
    if (path == '/groups/g-1/duels-standings') {
      return http.Response(
        'null',
        200,
        headers: const {'content-type': 'application/json'},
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

Future<void> _pump(
  WidgetTester tester,
  _Server server, {
  DateTime? now,
  Size size = const Size(1080, 2400),
  double textScale = 1,
}) async {
  final harness = buildCurrentMonthFixturesHarness(server.handle);
  addTearDown(harness.dispose);
  tester.view.physicalSize = size;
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        theme: AppTheme.dark,
        home: Scaffold(
          body: FriendsLeagueBoard(
            seasonId: 's-1',
            keyPrefix: 'friends',
            myUserId: 'u-1',
            monthFirstDay: DateTime(2026, 12),
            monthLastDay: DateTime(2026, 12, 31),
            now: () => now ?? _noon,
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('the opponent leads, the duels sit behind a pill', (
    tester,
  ) async {
    await _pump(tester, _Server());

    expect(
      tester.widget<Text>(find.byKey(const Key('friends.today.opponent'))).data,
      'Friend',
    );
    expect(
      find.byKey(const Key('friends.duels.duel.u-1.points')),
      findsNothing,
    );
    // NKfrc01: pill 1 is today's duels; the rooms sit behind pill 2.
    expect(find.byKey(const Key('friends.view.2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('friends.view.1')));
    await _settle(tester);

    expect(
      find.byKey(const Key('friends.duels.duel.u-1.points')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('friends.duels.mine')), findsNothing);
    expect(find.byKey(const Key('friends.view.2')), findsOneWidget);
    expect(find.byKey(const Key('friends.duels.day.label')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
