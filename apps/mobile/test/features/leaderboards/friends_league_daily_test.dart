/// A daily league inside the friends' tab, through the real board, the day
/// bar, the real `GroupsApi` and a fake server: the members' board of one
/// Riyadh day replaces the month's, and the bar walks the days from the one
/// the league was made on to today.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' as intl;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/widgets/friends_league_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

/// Noon in Riyadh on Monday 14 December 2026.
final DateTime _noon = DateTime.utc(2026, 12, 14, 9);

/// The windows asked for, as they travel: 00:00 to 00:00 Riyadh.
const String _d13 = '2026-12-12T21:00:00.000Z/2026-12-13T21:00:00.000Z';
const String _d14 = '2026-12-13T21:00:00.000Z/2026-12-14T21:00:00.000Z';
const String _d31 = '2026-12-30T21:00:00.000Z/2026-12-31T21:00:00.000Z';

final class _Server {
  _Server({this.createdAt = '2026-12-10T08:00:00.000Z'});

  final String createdAt;
  final List<String> windows = <String>[];

  Future<http.Response> handle(http.Request request) async {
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
                createdAt: createdAt,
                memberCount: 4,
                system: 'daily',
              ),
              role: 'owner',
              joinedAt: createdAt,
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
      final Map<String, String> query = request.url.queryParameters;
      windows.add('${query['from']}/${query['to']}');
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
    if (path == '/me/fixture-predictions') {
      return okJsonList(const []);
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

IconButton _button(WidgetTester tester, String name) =>
    tester.widget<IconButton>(find.byKey(Key('friends.day.$name')));

String? _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data;

String _date(int day) =>
    intl.DateFormat('EEEE d MMMM yyyy', 'ar').format(DateTime(2026, 12, day));

void main() {
  testWidgets('a daily league shows the members day of today', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server);

    expect(server.windows, <String>[_d14]);
    expect(_text(tester, 'friends.day.label'), _date(14));
    expect(_text(tester, 'friends.name'), 'Office');
    expect(
      _text(tester, 'friends.subtitle'),
      '4 أعضاء · يومي: ترتيب جديد كل يوم بنقاط مبارياته.',
    );
    expect(find.byKey(const Key('friends.item.p-friend')), findsOneWidget);
    expect(_button(tester, 'next').onPressed, isNull);
    expect(find.byKey(const Key('friends.day.latest')), findsNothing);
  });

  testWidgets('the bar walks back a day and returns', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server);

    await tester.tap(find.byKey(const Key('friends.day.previous')));
    await _settle(tester);

    expect(server.windows.last, _d13);
    expect(_text(tester, 'friends.day.label'), _date(13));
    expect(_button(tester, 'next').onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('friends.day.latest')));
    await _settle(tester);

    expect(_text(tester, 'friends.day.label'), _date(14));
  });

  testWidgets('the bar stops at the day the league was made', (tester) async {
    await _pump(tester, _Server(createdAt: '2026-12-14T05:00:00.000Z'));

    expect(_button(tester, 'previous').onPressed, isNull);
    expect(_button(tester, 'next').onPressed, isNull);
  });

  testWidgets('a finished month contest stays on its last day', (tester) async {
    final _Server server = _Server();
    await _pump(tester, server, now: DateTime.utc(2027, 1, 2, 9));

    expect(server.windows, <String>[_d31]);
    expect(_button(tester, 'next').onPressed, isNull);
  });

  testWidgets('the daily board holds at 360px and text x2', (tester) async {
    await _pump(tester, _Server(), size: const Size(360, 1200), textScale: 2);
    await tester.tap(find.byKey(const Key('friends.day.previous')));
    await _settle(tester);

    expect(find.byKey(const Key('friends.day.latest')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
