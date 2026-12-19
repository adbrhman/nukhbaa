/// A monthly league inside the friends' tab on a phone-sized screen
/// (NKpg01): the league's header, the tabs and the board scroll as one page,
/// so the header goes up with the finger instead of staying pinned above a
/// squeezed list.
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

Future<http.Response> _handle(http.Request request) async {
  final String path = request.url.path;
  if (path == '/me/groups') {
    return okJsonObject(
      MyGroupsDto(
        groups: <MyGroupEntryDto>[
          MyGroupEntryDto(
            group: GroupDto(
              id: 'g-1',
              name: 'Office',
              ownerId: 'u-1',
              inviteCode: 'ABCD23EFGH',
              createdAt: '2026-10-01T00:00:00.000Z',
              memberCount: 12,
              system: 'monthly',
            ),
            role: 'owner',
            joinedAt: '2026-10-01T00:00:00.000Z',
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
  if (path == '/groups/g-1/seasons/s-1/month-board') {
    return okJsonObject(
      FixtureLeaderboardDto(
        seasonId: 's-1',
        entries: <FixtureLeaderboardEntryDto>[
          for (int i = 1; i <= 12; i++)
            FixtureLeaderboardEntryDto(
              rank: i,
              participantId: 'p-$i',
              displayName: 'Friend $i',
              totalPoints: 100 - i,
              fixturesScored: 10,
            ),
        ],
      ).toJson(),
    );
  }
  return http.Response('not found', 404);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  testWidgets('the header goes up with the board on a phone screen', (
    tester,
  ) async {
    final harness = buildCurrentMonthFixturesHarness(_handle);
    addTearDown(harness.dispose);
    tester.view.physicalSize = const Size(360, 640);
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
          home: const Scaffold(
            body: FriendsLeagueBoard(
              seasonId: 's-1',
              keyPrefix: 'friends',
              myUserId: 'p-4',
            ),
          ),
        ),
      ),
    );
    await _settle(tester);

    expect(find.byKey(const Key('friends.page.scroll')), findsOneWidget);
    final double nameBefore = tester
        .getTopLeft(find.byKey(const Key('friends.name')))
        .dy;

    await tester.drag(
      find.byKey(const Key('friends.page.scroll')),
      const Offset(0, -240),
    );
    await _settle(tester);

    final double nameAfter = tester
        .getTopLeft(find.byKey(const Key('friends.name')))
        .dy;
    expect(nameAfter, lessThan(nameBefore));
    expect(tester.takeException(), isNull);
  });
}
