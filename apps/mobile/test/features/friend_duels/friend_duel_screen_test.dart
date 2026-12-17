/// The room page over the real `FriendDuelsApi` and a fake server.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/friend_duels/friend_duel_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';
import '../../support/leaderboards_harness.dart' show errorEnvelope;

// NKfdl27b
const FriendDuelSheetDto _sheet = FriendDuelSheetDto(
  duel: FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الأصدقاء',
    size: 10,
    status: 'running',
    memberCount: 10,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
    isMember: true,
  ),
  members: <FriendDuelMemberDto>[
    FriendDuelMemberDto(userId: 'u-1', displayName: 'سامي', isCreator: true),
    FriendDuelMemberDto(userId: 'u-2', displayName: 'نورة', isCreator: false),
  ],
  standings: <H2hStandingDto>[
    H2hStandingDto(
      rank: 1,
      userId: 'u-1',
      displayName: 'سامي',
      played: 1,
      won: 1,
      drawn: 0,
      lost: 0,
      leaguePoints: 3,
      pointsFor: 7,
      exactCount: 1,
      form: <String>[],
      isMe: true,
    ),
  ],
  rounds: <H2hRoundViewDto>[
    H2hRoundViewDto(
      round: 1,
      day: '2026-12-12',
      status: 'settled',
      fixtureCount: 3,
      opponentUserId: 'u-2',
      opponentName: 'نورة',
      myPoints: 7,
      opponentPoints: 4,
      result: 'win',
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  FriendDuelSheetDto sheet = _sheet,
  bool missing = false,
  double textScale = 1,
  Size size = const Size(400, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = buildCurrentMonthFixturesHarness((request) async {
    if (request.url.path != '/groups/g-1/duels/d-1') {
      return http.Response('not found', 404);
    }
    return missing
        ? errorEnvelope(404, 'friend_duel.not_found', 'Missing')
        : okJsonObject(sheet.toJson());
  });
  addTearDown(harness.dispose);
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
        home: const FriendDuelScreen(groupId: 'g-1', duelId: 'd-1'),
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  testWidgets('a room shows its status, table, rounds and members', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('غرفة الأصدقاء'), findsOneWidget);
    expect(find.text('المقاعد: 10 من 10'), findsOneWidget);
    expect(find.byKey(const Key('duel.standings.u-1')), findsOneWidget);
    expect(find.byKey(const Key('h2h.round.1')), findsOneWidget);
    expect(find.byKey(const Key('duel.member.u-2')), findsOneWidget);
  });

  testWidgets('a missing room says so and offers a retry', (tester) async {
    await _pump(tester, missing: true);
    expect(find.text('الغرفة غير موجودة.'), findsOneWidget);
    expect(find.byKey(const Key('duel.retry')), findsOneWidget);
  });

  testWidgets('the rounds read in order: playing, coming, finished', (
    tester,
  ) async {
    H2hRoundViewDto round(int n, String status) => H2hRoundViewDto(
      round: n,
      day: '2026-12-1$n',
      status: status,
      fixtureCount: 3,
    );
    await _pump(
      tester,
      sheet: FriendDuelSheetDto(
        duel: _sheet.duel,
        members: _sheet.members,
        standings: _sheet.standings,
        rounds: <H2hRoundViewDto>[
          round(1, 'settled'),
          round(2, 'settled'),
          round(3, 'live'),
          round(4, 'upcoming'),
          round(5, 'upcoming'),
        ],
      ),
    );
    double top(int n) => tester.getTopLeft(find.byKey(Key('h2h.round.$n'))).dy;
    expect(top(3), lessThan(top(4)));
    expect(top(4), lessThan(top(5)));
    expect(top(5), lessThan(top(2)));
    expect(top(2), lessThan(top(1)));
  });

  testWidgets('the page holds at 360px with text x2', (tester) async {
    await _pump(tester, textScale: 2, size: const Size(360, 4000));
    expect(find.byKey(const Key('duel.member.u-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
