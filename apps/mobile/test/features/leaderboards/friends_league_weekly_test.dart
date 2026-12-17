/// A weekly league inside the friends' tab, through the real board, the
/// week bar, the real `GroupsApi` and a fake server: the board of the
/// members' week replaces the month's, the bar walks from week to week, and
/// a monthly league is as it was.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/week_keys.dart';
import 'package:mobile/features/leaderboards/widgets/friends_league_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

final class _Server {
  _Server({this.system = 'weekly'});

  final String system;
  final List<String> paths = <String>[];

  Future<http.Response> handle(http.Request request) async {
    final String path = request.url.path;
    paths.add(path);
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
                memberCount: 4,
                system: system,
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
    if (path.startsWith('/groups/g-1/week-board/')) {
      return okJsonObject(<String, Object?>{
        'schema_version': 1,
        'week': path.split('/').last,
        'starts_at': '2026-11-22T21:00:00.000Z',
        'ends_at': '2026-11-29T21:00:00.000Z',
        'is_over': false,
        'entries': <Object?>[
          <String, Object?>{
            'rank': 1,
            'user_id': 'u-2',
            'display_name': 'Friend',
            'points': 9,
            'exact_count': 2,
            'outcome_count': 1,
            'decided_count': 4,
            'fixtures_scored': 4,
          },
        ],
      });
    }
    if (path == '/groups/g-1/seasons/s-1/month-board') {
      return okJsonObject(
        const FixtureLeaderboardDto(
          seasonId: 's-1',
          entries: <FixtureLeaderboardEntryDto>[
            FixtureLeaderboardEntryDto(
              rank: 1,
              participantId: 'p-friend',
              displayName: 'Friend',
              totalPoints: 9,
              fixturesScored: 4,
            ),
          ],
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

Future<void> _pump(
  WidgetTester tester,
  _Server server, {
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
        home: const Scaffold(
          body: FriendsLeagueBoard(
            seasonId: 's-1',
            keyPrefix: 'friends',
            myUserId: 'u-2',
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  final String current = WeekKeys.mondayKeyOf(DateTime.now());

  testWidgets('a weekly league shows the members week, not the month', (
    tester,
  ) async {
    final _Server server = _Server();
    await _pump(tester, server);

    expect(server.paths, contains('/groups/g-1/week-board/$current'));
    expect(
      server.paths.where((String p) => p.endsWith('/month-board')),
      isEmpty,
    );
    expect(find.byKey(const Key('friends.week.label')), findsOneWidget);
    expect(find.byKey(const Key('friends.item.u-2')), findsOneWidget);
    expect(find.text('Friend'), findsWidgets);
    expect(
      tester.widget<Text>(find.byKey(const Key('friends.name'))).data,
      'Office',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('friends.subtitle'))).data,
      '4 أعضاء · أسبوعي: ترتيب جديد كل اثنين، حتى الأحد بتوقيت الرياض.',
    );
  });

  testWidgets('the bar walks back to the week before', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server);
    final String before = WeekKeys.shifted(current, -1)!;

    await tester.tap(find.byKey(const Key('friends.week.previous')));
    await _settle(tester);

    expect(server.paths, contains('/groups/g-1/week-board/$before'));
    expect(find.byKey(const Key('friends.week.current')), findsOneWidget);
  });

  testWidgets('a monthly league is as it was', (tester) async {
    final _Server server = _Server(system: 'monthly');
    await _pump(tester, server);

    expect(server.paths, contains('/groups/g-1/seasons/s-1/month-board'));
    expect(
      server.paths.where((String p) => p.contains('/week-board/')),
      isEmpty,
    );
    expect(find.byKey(const Key('friends.week.label')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('friends.name'))).data,
      'Office',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('friends.subtitle'))).data,
      '4 أعضاء · شهري: نقاط توقعاتكم في مباريات الشهر.',
    );
  });

  testWidgets('the weekly board holds at 360px and text x2', (tester) async {
    await _pump(tester, _Server(), size: const Size(360, 1200), textScale: 2);

    expect(find.byKey(const Key('friends.week.label')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
