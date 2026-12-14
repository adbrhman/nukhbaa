import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/auth/session_state.dart';
import 'package:mobile/features/friend_duels/friend_duel_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';
import '../../support/leaderboards_harness.dart' show errorEnvelope;

// NKtlg11b3
const String _base = '/groups/g-1/duels/d-1';
const String _dot = '\u00b7';

/// Four teams: the semi-finals are rounds 1 and 2, the final rounds 3 and 4.
/// The old rule (the final is the round numbered by the teams) called round 4
/// the final and round 3 a plain round.
final FriendDuelSheetDto _room = FriendDuelSheetDto(
  duel: const FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الفرق',
    size: 24,
    status: 'running',
    memberCount: 4,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
    mode: FriendDuelDto.modeTeams,
    teamSize: 6,
    isMember: true,
  ),
  members: const <FriendDuelMemberDto>[
    FriendDuelMemberDto(
      userId: 'u-1',
      displayName: 'سامي',
      isCreator: true,
      teamId: 't-1',
    ),
  ],
  teams: const <FriendDuelTeamDto>[
    FriendDuelTeamDto(id: 't-1', name: 'الصقور', leaderId: 'u-1'),
    FriendDuelTeamDto(id: 't-2', name: 'النسور', leaderId: 'u-7'),
    FriendDuelTeamDto(id: 't-3', name: 'الفهود', leaderId: 'u-13'),
    FriendDuelTeamDto(id: 't-4', name: 'الذئاب', leaderId: 'u-19'),
  ],
  rounds: <H2hRoundViewDto>[
    for (var n = 1; n <= 4; n++)
      H2hRoundViewDto(
        round: n,
        day: '2026-12-1$n',
        status: 'upcoming',
        fixtureCount: 1,
        opponentUserId: n <= 2 ? 't-2' : 't-3',
        opponentName: n <= 2 ? 'النسور' : 'الفهود',
      ),
  ],
);

const FriendDuelTiesDto _ties = FriendDuelTiesDto(
  stageCount: 2,
  ties: <FriendDuelTieDto>[
    FriendDuelTieDto(
      id: 'a',
      stage: 1,
      place: 0,
      firstTeamId: 't-1',
      secondTeamId: 't-2',
      legs: <FriendDuelTieLegDto>[
        FriendDuelTieLegDto(legNo: 1, round: 1, hostTeamId: 't-1'),
        FriendDuelTieLegDto(legNo: 2, round: 2, hostTeamId: 't-2'),
      ],
    ),
    FriendDuelTieDto(
      id: 'b',
      stage: 1,
      place: 1,
      firstTeamId: 't-3',
      secondTeamId: 't-4',
      legs: <FriendDuelTieLegDto>[
        FriendDuelTieLegDto(legNo: 1, round: 1, hostTeamId: 't-3'),
        FriendDuelTieLegDto(legNo: 2, round: 2, hostTeamId: 't-4'),
      ],
    ),
    FriendDuelTieDto(
      id: 'c',
      stage: 2,
      place: 0,
      firstTeamId: 't-1',
      secondTeamId: 't-3',
      legs: <FriendDuelTieLegDto>[
        FriendDuelTieLegDto(legNo: 1, round: 3, hostTeamId: 't-1'),
        FriendDuelTieLegDto(legNo: 2, round: 4, hostTeamId: 't-3'),
      ],
    ),
  ],
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// A round tile whose title starts with [prefix].
Finder _tile(String prefix) => find.byWidgetPredicate(
  (Widget w) => w is Text && (w.data ?? '').startsWith(prefix),
);

Future<void> _open(WidgetTester tester, {FriendDuelTiesDto? ties}) async {
  tester.view.physicalSize = const Size(400, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = buildCurrentMonthFixturesHarness((request) async {
    return switch (request.url.path) {
      _base => okJsonObject(_room.toJson()),
      '$_base/ties' =>
        ties == null
            ? errorEnvelope(404, 'friend_duel.not_found', 'Missing')
            : okJsonObject(ties.toJson()),
      _ => errorEnvelope(404, 'friend_duel.not_found', 'Missing'),
    };
  });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        sessionControllerProvider.overrideWithBuild(
          (ref, notifier) => const SessionAuthenticated(
            AuthenticatedUserDto(userId: 'u-1', role: 'user', status: 'active'),
          ),
        ),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('ar'),
        home: const FriendDuelScreen(groupId: 'g-1', duelId: 'd-1'),
      ),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('each leg is named by its tie and the final by its stage', (
    tester,
  ) async {
    await _open(tester, ties: _ties);

    expect(_tile('نصف النهائي $_dot الذهاب'), findsOneWidget);
    expect(_tile('نصف النهائي $_dot الإياب'), findsOneWidget);
    expect(_tile('النهائي $_dot الذهاب'), findsOneWidget);
    expect(_tile('النهائي $_dot الإياب'), findsOneWidget);
    expect(_tile('الجولة'), findsNothing);
  });

  testWidgets('a leg of the final opens a page titled by its stage', (
    tester,
  ) async {
    await _open(tester, ties: _ties);

    await tester.tap(_tile('النهائي $_dot الذهاب'));
    await _settle(tester);

    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('النهائي $_dot الذهاب'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('without the ties no round is called the final', (tester) async {
    await _open(tester);

    expect(_tile('الجولة 4'), findsOneWidget);
    expect(_tile('النهائي $_dot'), findsNothing);
  });
}
