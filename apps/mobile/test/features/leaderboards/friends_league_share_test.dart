// NKwag02
/// Sharing a friends' league's standings (wag02), through the real board, the
/// real `GroupsApi` and a fake server: the button hands the share sheet the
/// board on screen as the server ranked it, for the period shown, with the
/// league's link at the end; it stays away while nothing is ranked.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/groups/league_invite.dart';
import 'package:mobile/features/leaderboards/widgets/friends_league_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

/// Noon in Riyadh on Thursday 17 December 2026.
final DateTime _noon = DateTime.utc(2026, 12, 17, 9);

/// The start of Riyadh's 16th, as its day window travels.
const String _from16 = '2026-12-15T21:00:00.000Z';

final String _link = leagueLinkFor('ABCD23EFGH');

final class _Server {
  _Server({required this.system, this.ranked = true});

  final String system;

  /// Whether the boards have players; false answers every board empty.
  final bool ranked;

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
                createdAt: '2026-12-10T08:00:00.000Z',
                memberCount: 4,
                system: system,
              ),
              role: 'owner',
              joinedAt: '2026-12-10T08:00:00.000Z',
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
        'starts_at': '2026-12-12T21:00:00.000Z',
        'ends_at': '2026-12-19T21:00:00.000Z',
        'is_over': false,
        'entries': <Object?>[
          if (ranked)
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
      final bool sixteenth = request.url.queryParameters['from'] == _from16;
      return okJsonObject(
        FixtureLeaderboardDto(
          seasonId: 's-1',
          entries: <FixtureLeaderboardEntryDto>[
            if (ranked && sixteenth)
              const FixtureLeaderboardEntryDto(
                rank: 1,
                participantId: 'p-friend',
                displayName: 'Friend',
                totalPoints: 4,
                fixturesScored: 2,
              ),
            if (ranked && !sixteenth) ...const <FixtureLeaderboardEntryDto>[
              FixtureLeaderboardEntryDto(
                rank: 1,
                participantId: 'p-friend',
                displayName: 'Friend',
                totalPoints: 9,
                fixturesScored: 4,
              ),
              FixtureLeaderboardEntryDto(
                rank: 2,
                participantId: 'p-me',
                displayName: 'Me',
                totalPoints: 6,
                fixturesScored: 4,
              ),
            ],
          ],
        ).toJson(),
      );
    }
    if (path.startsWith('/groups/g-1/duels-day/')) {
      return okJsonObject(
        const GroupDuelDayDto(
          cycleNo: 2,
          rosterSize: 2,
          day: '2026-12-17',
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
      if (!ranked) {
        return http.Response(
          'null',
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return okJsonObject(
        const GroupDuelStandingsDto(
          cycleNo: 2,
          startsOn: '2026-12-10',
          daysInCycle: 11,
          settledDays: 3,
          isComplete: false,
          rows: <GroupDuelStandingRowDto>[
            GroupDuelStandingRowDto(
              userId: 'u-1',
              name: 'Me',
              rank: 1,
              played: 3,
              wins: 2,
              draws: 1,
              losses: 0,
              pointsFor: 20,
              leaguePoints: 7,
            ),
            GroupDuelStandingRowDto(
              userId: 'u-2',
              name: 'Friend',
              rank: 2,
              played: 3,
              wins: 1,
              draws: 1,
              losses: 1,
              pointsFor: 15,
              leaguePoints: 4,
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
  _Server server,
  List<String> shared, {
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
            now: () => _noon,
            share: (String text) async => shared.add(text),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('a monthly league shares its month board', (tester) async {
    final List<String> shared = <String>[];
    await _pump(tester, _Server(system: 'monthly'), shared);

    await tester.tap(find.byKey(const Key('friends.share')));
    await tester.pump();

    expect(shared, <String>[
      'ترتيب شلة «Office» · شهر ديسمبر\n'
          '1. Friend — 9\n'
          '2. Me — 6\n'
          '\n'
          'انضم: $_link',
    ]);
  });

  testWidgets('a daily league shares the day on screen', (tester) async {
    final List<String> shared = <String>[];
    await _pump(tester, _Server(system: 'daily'), shared);

    await tester.tap(find.byKey(const Key('friends.share')));
    await tester.pump();
    expect(shared.single, startsWith('ترتيب شلة «Office» · اليوم 17 ديسمبر\n'));
    expect(shared.single, contains('\n1. Friend — 9\n2. Me — 6\n'));

    await tester.tap(find.byKey(const Key('friends.day.previous')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('friends.share')));
    await tester.pump();

    expect(shared.last, startsWith('ترتيب شلة «Office» · يوم 16 ديسمبر\n'));
    expect(shared.last, contains('\n1. Friend — 4\n'));
    expect(shared.last, isNot(contains('Me')));
    expect(shared.last, endsWith('انضم: $_link'));
  });

  testWidgets('a weekly league shares the week on screen', (tester) async {
    final List<String> shared = <String>[];
    await _pump(tester, _Server(system: 'weekly'), shared);

    await tester.tap(find.byKey(const Key('friends.share')));
    await tester.pump();

    expect(shared.single, startsWith('ترتيب شلة «Office» · الأسبوع من '));
    expect(shared.single, contains('\n1. Friend — 9\n'));
    expect(shared.single, endsWith('انضم: $_link'));
  });

  testWidgets('no button while a monthly board has no players', (tester) async {
    await _pump(tester, _Server(system: 'monthly', ranked: false), <String>[]);

    expect(find.byKey(const Key('friends.share')), findsNothing);
  });

  testWidgets('no button while a weekly board has no players', (tester) async {
    await _pump(tester, _Server(system: 'weekly', ranked: false), <String>[]);

    expect(find.byKey(const Key('friends.share')), findsNothing);
  });

  testWidgets('the button holds at 360px and text x2', (tester) async {
    await _pump(
      tester,
      _Server(system: 'monthly'),
      <String>[],
      size: const Size(360, 1200),
      textScale: 2,
    );

    expect(find.byKey(const Key('friends.share')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a duels league shares its cycle standings', (tester) async {
    final List<String> shared = <String>[];
    await _pump(tester, _Server(system: 'duels'), shared);

    await tester.tap(find.byKey(const Key('friends.share')));
    await tester.pump();

    expect(shared, <String>[
      'ترتيب شلة «Office» · الدورة 2\n'
          '1. Me — 7 نقاط دوري · فوز 2 · تعادل 1 · خسارة 0\n'
          '2. Friend — 4 نقاط دوري · فوز 1 · تعادل 1 · خسارة 1\n'
          '\n'
          'انضم: $_link',
    ]);
  });

  testWidgets('the share stays on the league card across the tabs', (
    tester,
  ) async {
    await _pump(tester, _Server(system: 'duels'), <String>[]);
    expect(find.byKey(const Key('friends.share')), findsOneWidget);

    await tester.tap(find.byKey(const Key('friends.view.1')));
    await _settle(tester);
    expect(find.byKey(const Key('friends.share')), findsOneWidget);

    await tester.tap(find.byKey(const Key('friends.view.0')));
    await _settle(tester);
    expect(find.byKey(const Key('friends.share')), findsOneWidget);
  });

  testWidgets('no duels button before a cycle has standings', (tester) async {
    await _pump(tester, _Server(system: 'duels', ranked: false), <String>[]);

    expect(find.byKey(const Key('friends.share')), findsNothing);
  });
}
