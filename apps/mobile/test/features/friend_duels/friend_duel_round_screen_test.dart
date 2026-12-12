/// A round of a room, opened from the room's page.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/friend_duels/friend_duel_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

// NKfdl27c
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

const FriendDuelRoundDto _round = FriendDuelRoundDto(
  round: 1,
  status: 'live',
  opponentUserId: 'u-2',
  fixtures: <H2hRoundFixtureDto>[
    H2hRoundFixtureDto(
      fixtureId: 'f-1',
      homeTeam: 'Home',
      awayTeam: 'Away',
      state: 'live',
      theirsHidden: false,
      mine: H2hPickDto(homeGoals: 2, awayGoals: 1, isDouble: false),
      theirs: H2hPickDto(homeGoals: 0, awayGoals: 0, isDouble: false),
    ),
    H2hRoundFixtureDto(
      fixtureId: 'f-2',
      homeTeam: 'Third',
      awayTeam: 'Fourth',
      state: 'not_started',
      theirsHidden: true,
    ),
  ],
);

Future<void> _openRound(
  WidgetTester tester, {
  double textScale = 1,
  Size size = const Size(400, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = buildCurrentMonthFixturesHarness((request) async {
    return switch (request.url.path) {
      '/groups/g-1/duels/d-1' => okJsonObject(_sheet.toJson()),
      '/groups/g-1/duels/d-1/rounds/1' => okJsonObject(_round.toJson()),
      _ => http.Response('not found', 404),
    };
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
  Future<void> settle() async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
  }

  await settle();
  await tester.ensureVisible(find.byKey(const Key('h2h.round.1')));
  await tester.tap(find.byKey(const Key('h2h.round.1')));
  await settle();
}

void main() {
  testWidgets('a round opens and hides the pick of a match not started', (
    tester,
  ) async {
    await _openRound(tester);
    expect(find.text('ضد نورة'), findsOneWidget);
    expect(find.byKey(const Key('h2h.fixture.f-1.theirs')), findsOneWidget);
    expect(find.byKey(const Key('h2h.fixture.f-2.hidden')), findsOneWidget);
    expect(find.byKey(const Key('h2h.fixture.f-2.theirs')), findsNothing);
  });

  testWidgets('the round holds at 360px with text x2', (tester) async {
    await _openRound(tester, textScale: 2, size: const Size(360, 4000));
    expect(find.byKey(const Key('h2h.fixture.f-2.mine')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
