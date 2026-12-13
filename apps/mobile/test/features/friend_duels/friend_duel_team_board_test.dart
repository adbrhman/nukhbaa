/// A team room's board and round page over the real `FriendDuelsApi`.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/auth/session_state.dart';
import 'package:mobile/features/friend_duels/friend_duel_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

// NKtmd11d
/// A finished room of two teams whose stored champion is the second.
const FriendDuelSheetDto _sheet = FriendDuelSheetDto(
  duel: FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الفرق',
    size: 12,
    status: 'finished',
    memberCount: 12,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
    isMember: true,
    mode: FriendDuelDto.modeTeams,
    teamSize: 6,
    championTeamId: 't-2',
    championTeamName: 'النمور',
  ),
  members: <FriendDuelMemberDto>[
    FriendDuelMemberDto(
      userId: 'u-1',
      displayName: 'سامي',
      isCreator: true,
      teamId: 't-1',
    ),
    FriendDuelMemberDto(
      userId: 'u-2',
      displayName: 'نورة',
      isCreator: false,
      teamId: 't-2',
    ),
  ],
  teams: <FriendDuelTeamDto>[
    FriendDuelTeamDto(id: 't-1', name: 'الصقور', leaderId: 'u-1'),
    FriendDuelTeamDto(id: 't-2', name: 'النمور', leaderId: 'u-2'),
  ],
  rounds: <H2hRoundViewDto>[
    H2hRoundViewDto(
      round: 1,
      day: '2026-12-12',
      status: 'settled',
      fixtureCount: 1,
      opponentUserId: 't-2',
      opponentName: 'النمور',
      myPoints: 7,
      opponentPoints: 4,
      result: 'win',
    ),
  ],
  finalMatch: FriendDuelFinalDto(
    firstUserId: 't-1',
    firstName: 'الصقور',
    secondUserId: 't-2',
    secondName: 'النمور',
    winnerUserId: 't-1',
    outcome: 'total',
  ),
);

FriendDuelTeamRoundDto _round({required bool hidden}) => FriendDuelTeamRoundDto(
  round: 1,
  status: hidden ? 'upcoming' : 'settled',
  teamId: 't-1',
  opponentTeamId: hidden ? null : 't-2',
  opponentHidden: hidden,
  opponentIds: hidden ? const <String>[] : const <String>['u-2'],
  fixtures: <FriendDuelTeamRoundFixtureDto>[
    FriendDuelTeamRoundFixtureDto(
      fixtureId: 'f-1',
      homeTeam: 'Al Hilal',
      awayTeam: 'Al Nassr',
      state: hidden ? 'not_started' : 'finished',
      picksHidden: hidden,
      picks: hidden
          ? const <FriendDuelPlayerPickDto>[]
          : const <FriendDuelPlayerPickDto>[
              FriendDuelPlayerPickDto(
                userId: 'u-2',
                pick: H2hPickDto(homeGoals: 2, awayGoals: 1, isDouble: true),
              ),
            ],
    ),
  ],
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _open(
  WidgetTester tester, {
  bool hidden = false,
  double textScale = 1,
  Size size = const Size(400, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = buildCurrentMonthFixturesHarness(
    (request) async => switch (request.url.path) {
      '/groups/g-1/duels/d-1' => okJsonObject(_sheet.toJson()),
      '/groups/g-1/duels/d-1/rounds/1' => okJsonObject(
        _round(hidden: hidden).toJson(),
      ),
      _ => http.Response('not found', 404),
    },
  );
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        sessionControllerProvider.overrideWithBuild(
          (ref, notifier) => SessionAuthenticated(
            AuthenticatedUserDto(userId: 'u-1', role: 'user', status: 'active'),
          ),
        ),
      ],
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
  await _settle(tester);
}

Future<void> _openRound(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('h2h.round.1')));
  await _settle(tester);
}

void main() {
  testWidgets('the champion is the stored team, not the final', (tester) async {
    await _open(tester);
    expect(find.text('بطل غرفة الفرق: النمور'), findsOneWidget);
    expect(find.text('حُسم بمجموع النقاط في الترتيب'), findsOneWidget);
  });

  testWidgets('a round shows the opposing team and its picks', (tester) async {
    await _open(tester);
    await _openRound(tester);
    expect(find.text('ضد النمور'), findsOneWidget);
    expect(find.byKey(const Key('duel.pick.f-1.u-2')), findsOneWidget);
    expect(find.text('نورة (الخصم)'), findsOneWidget);
  });

  testWidgets('before kickoff nobody else is shown', (tester) async {
    await _open(tester, hidden: true);
    await _openRound(tester);
    expect(find.byKey(const Key('duel.round.hiddenNote')), findsOneWidget);
    expect(find.byKey(const Key('duel.pick.f-1.u-2')), findsNothing);
  });

  testWidgets('the round holds at 360px with text x2', (tester) async {
    final List<FlutterErrorDetails> errors = <FlutterErrorDetails>[];
    final void Function(FlutterErrorDetails)? previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previous);
    await _open(tester, textScale: 2, size: const Size(360, 4000));
    await _openRound(tester);
    expect(find.byKey(const Key('duel.pick.f-1.u-2')), findsOneWidget);
    expect(
      errors.map((e) => e.toDiagnosticsNode().toStringDeep()).toList(),
      isEmpty,
    );
  });
}
