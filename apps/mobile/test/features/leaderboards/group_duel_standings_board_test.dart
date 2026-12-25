/// The standings of a cycle of a `duels` group through the real board, the
/// real `GroupsApi` and a fake server (sqd08e): the server's lines are drawn
/// as counted, a cycle that does not exist says so in words, and the
/// viewer's own line is marked.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/group_duel_texts.dart';
import 'package:mobile/features/leaderboards/widgets/group_duel_standings_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

final class _Server {
  /// null means: no cycle (the server answers a literal JSON null).
  final Map<String, Object?>? standings;

  _Server({this.standings});

  final List<String> paths = <String>[];

  Future<http.Response> handle(http.Request request) async {
    final String path = request.url.path;
    paths.add(path);
    if (path == '/groups/g-1/duels-standings') {
      final Map<String, Object?>? body = standings;
      return body == null
          ? http.Response(
              'null',
              200,
              headers: const {'content-type': 'application/json'},
            )
          : okJsonObject(body);
    }
    return http.Response('not found', 404);
  }
}

Map<String, Object?> _cycle() => GroupDuelStandingsDto(
  cycleNo: 2,
  startsOn: '2026-12-08',
  daysInCycle: 4,
  settledDays: 1,
  isComplete: false,
  rows: <GroupDuelStandingRowDto>[
    GroupDuelStandingRowDto(
      userId: 'u-2',
      name: 'Friend',
      rank: 1,
      played: 1,
      wins: 1,
      draws: 0,
      losses: 0,
      pointsFor: 9,
      leaguePoints: 3,
    ),
    GroupDuelStandingRowDto(
      userId: 'u-1',
      name: 'Me',
      rank: 2,
      played: 1,
      wins: 0,
      draws: 1,
      losses: 0,
      pointsFor: 5,
      leaguePoints: 1,
    ),
    GroupDuelStandingRowDto(
      userId: 'u-9',
      rank: 3,
      played: 0,
      wins: 0,
      draws: 0,
      losses: 0,
      pointsFor: 0,
      leaguePoints: 0,
    ),
  ],
).toJson();

// NKsqd13: two members share place 2; the leader and the last stand alone.
Map<String, Object?> _tiedCycle() => GroupDuelStandingsDto(
  cycleNo: 1,
  startsOn: '2026-12-08',
  daysInCycle: 4,
  settledDays: 1,
  isComplete: false,
  rows: <GroupDuelStandingRowDto>[
    GroupDuelStandingRowDto(
      userId: 'u-3',
      name: 'C',
      rank: 1,
      played: 1,
      wins: 1,
      draws: 0,
      losses: 0,
      pointsFor: 9,
      leaguePoints: 3,
    ),
    GroupDuelStandingRowDto(
      userId: 'u-1',
      name: 'A',
      rank: 2,
      played: 1,
      wins: 0,
      draws: 1,
      losses: 0,
      pointsFor: 5,
      leaguePoints: 1,
    ),
    GroupDuelStandingRowDto(
      userId: 'u-2',
      name: 'B',
      rank: 2,
      played: 1,
      wins: 0,
      draws: 1,
      losses: 0,
      pointsFor: 5,
      leaguePoints: 1,
    ),
  ],
).toJson();

// NKsqd16: the leader won 9-4, the second lost 4-9, the last has not played.
Map<String, Object?> _dueledCycle() => GroupDuelStandingsDto(
  cycleNo: 2,
  startsOn: '2026-12-08',
  daysInCycle: 4,
  settledDays: 1,
  isComplete: false,
  rows: <GroupDuelStandingRowDto>[
    GroupDuelStandingRowDto(
      userId: 'u-2',
      name: 'Friend',
      rank: 1,
      played: 1,
      wins: 1,
      draws: 0,
      losses: 0,
      pointsFor: 9,
      leaguePoints: 3,
      lastDuel: GroupDuelLastDuelDto(
        opponentId: 'u-1',
        opponentName: 'Me',
        outcome: GroupDuelLastDuelDto.outcomeWin,
        ownPoints: 9,
        opponentPoints: 4,
      ),
    ),
    GroupDuelStandingRowDto(
      userId: 'u-1',
      name: 'Me',
      rank: 2,
      played: 1,
      wins: 0,
      draws: 0,
      losses: 1,
      pointsFor: 4,
      leaguePoints: 0,
      lastDuel: GroupDuelLastDuelDto(
        opponentId: 'u-2',
        opponentName: 'Friend',
        outcome: GroupDuelLastDuelDto.outcomeLoss,
        ownPoints: 4,
        opponentPoints: 9,
      ),
    ),
    GroupDuelStandingRowDto(
      userId: 'u-9',
      rank: 3,
      played: 0,
      wins: 0,
      draws: 0,
      losses: 0,
      pointsFor: 0,
      leaguePoints: 0,
    ),
  ],
).toJson();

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
        home: Scaffold(
          body: GroupDuelStandingsBoard(
            groupId: 'g-1',
            keyPrefix: 'duels',
            myUserId: 'u-1',
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  test('the counted day follows the cycle length (scr18)', () {
    expect(groupDuelCycleLine(1, 0, 2), 'الدورة 1 · 0 من يومين');
    expect(groupDuelCycleLine(1, 1, 4), 'الدورة 1 · 1 من 4 أيام');
    expect(groupDuelCycleLine(1, 8, 11), 'الدورة 1 · 8 من 11 يوماً');
  });

  testWidgets('the lines the server counted are drawn as they came', (
    tester,
  ) async {
    final _Server server = _Server(standings: _cycle());
    await _pump(tester, server);

    expect(server.paths, contains('/groups/g-1/duels-standings'));
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.cycle'))).data,
      'الدورة 2 · 1 من 4 أيام',
    );
    expect(find.text('Friend'), findsOneWidget);
    expect(find.text('Me'), findsOneWidget);
    // A member who left the group keeps their line, called a former
    // member and never by the raw id (NKsqd10r7).
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.item.u-9.name'))).data,
      'عضو سابق',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.item.u-2.points'))).data,
      '3',
    );
    // One number per line, named once; the rules sit behind the info button.
    expect(
      tester
          .widget<Text>(find.byKey(const Key('duels.item.u-2.pointsUnit')))
          .data,
      'نقاط',
    );
    expect(find.byKey(const Key('duels.item.u-2.pointsFor')), findsNothing);
    expect(find.byKey(const Key('duels.legend')), findsNothing);
    await tester.tap(find.byKey(const Key('duels.info')));
    await _settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.legend'))).data,
      contains('عند التساوي'),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.item.u-1.record'))).data,
      'فوز 0 · تعادل 1 · خسارة 0',
    );
  });

  // NKsqd13: a shared place is the same number on both lines, no extra mark.
  testWidgets('members who share a place show the same number', (tester) async {
    await _pump(tester, _Server(standings: _tiedCycle()));

    String rankOf(String id) =>
        tester.widget<Text>(find.byKey(Key('duels.item.$id.rank'))).data!;
    expect(rankOf('u-1'), '2');
    expect(rankOf('u-2'), '2');
    expect(rankOf('u-3'), '1');
    expect(find.byKey(const Key('duels.item.u-1.sharedRank')), findsNothing);
  });

  // NKsqd16: a line no longer carries the latest duel (the day's duels tab
  // does); it holds at 360px and text x2 with one number.
  testWidgets('a line holds at 360px and text x2 with one number', (
    tester,
  ) async {
    await _pump(
      tester,
      _Server(standings: _dueledCycle()),
      size: const Size(360, 1200),
      textScale: 2,
    );

    expect(find.byKey(const Key('duels.item.u-1.points')), findsOneWidget);
    expect(find.byKey(const Key('duels.item.u-1.lastDuel')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a cycle that does not exist says so in words', (tester) async {
    final _Server server = _Server(standings: null);
    await _pump(tester, server);

    expect(find.byKey(const Key('duels.empty')), findsOneWidget);
    expect(
      find.text('لا ترتيب بعد. يظهر بعد حسم مباريات أول يوم.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('browse.error')), findsNothing);
  });

  testWidgets('a refused read shows its error and a retry', (tester) async {
    final harness = buildCurrentMonthFixturesHarness(
      (_) async => http.Response(
        '{"schema_version":1,"code":"group.not_a_member","message":"no"}',
        401,
        headers: const {'content-type': 'application/json'},
      ),
    );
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
          home: const Scaffold(
            body: GroupDuelStandingsBoard(groupId: 'g-1', keyPrefix: 'duels'),
          ),
        ),
      ),
    );
    await _settle(tester);

    expect(find.byKey(const Key('duels.retry')), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('duels.retry')),
              matching: find.byType(Text),
            ),
          )
          .data,
      'هذه المواجهات لأعضاء الشلة فقط.',
    );
  });

  testWidgets('the standings hold at 360px and text x2', (tester) async {
    await _pump(
      tester,
      _Server(standings: _cycle()),
      size: const Size(360, 1200),
      textScale: 2,
    );

    expect(find.byKey(const Key('duels.item.u-2.name')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
