/// The ties page, opened from the room's page, over the real
/// `FriendDuelsApi` and a fake server.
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
import '../../support/leaderboards_harness.dart' show errorEnvelope;

// NKtlg11
const String _base = '/groups/g-1/duels/d-1';

FriendDuelSheetDto _room(String status) => FriendDuelSheetDto(
  duel: FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الفرق',
    size: 18,
    status: status,
    memberCount: 3,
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
      firstTotal: 14,
      secondTotal: 11,
      winnerTeamId: 't-1',
      decidedBy: 'aggregate',
      legs: <FriendDuelTieLegDto>[
        FriendDuelTieLegDto(
          legNo: 1,
          round: 1,
          hostTeamId: 't-1',
          firstPoints: 7,
          secondPoints: 5,
        ),
        FriendDuelTieLegDto(
          legNo: 2,
          round: 2,
          hostTeamId: 't-2',
          firstPoints: 7,
          secondPoints: 6,
        ),
      ],
    ),
    FriendDuelTieDto(
      id: 'b',
      stage: 1,
      place: 1,
      firstTeamId: 't-3',
      winnerTeamId: 't-3',
      decidedBy: 'bye',
    ),
    FriendDuelTieDto(
      id: 'c',
      stage: 2,
      place: 0,
      firstTeamId: 't-1',
      secondTeamId: 't-3',
      legs: <FriendDuelTieLegDto>[
        FriendDuelTieLegDto(legNo: 1, round: 3, hostTeamId: 't-3'),
      ],
    ),
  ],
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Finder _key(String key) => find.byKey(Key(key));

/// Opens the room's page, then the ties page when its button is there.
Future<void> _open(
  WidgetTester tester, {
  String status = 'running',
  FriendDuelTiesDto? ties = _ties,
  double textScale = 1,
  Size size = const Size(400, 3000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = buildCurrentMonthFixturesHarness((request) async {
    return switch (request.url.path) {
      _base => okJsonObject(_room(status).toJson()),
      '$_base/ties' =>
        ties == null
            ? errorEnvelope(404, 'friend_duel.not_found', 'Missing')
            : okJsonObject(ties.toJson()),
      _ => http.Response('not found', 404),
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
  if (_key('duel.team.ties').evaluate().isNotEmpty) {
    await tester.tap(_key('duel.team.ties'));
    await _settle(tester);
  }
}

void main() {
  testWidgets('a gathering room offers no ties', (tester) async {
    await _open(tester, status: 'gathering');
    expect(_key('duel.team.ties'), findsNothing);
    expect(_key('duel.team.distribute'), findsOneWidget);
  });

  testWidgets('ties show stages, totals, legs and the bye', (tester) async {
    await _open(tester);
    expect(find.text('نصف النهائي'), findsOneWidget);
    expect(find.text('النهائي'), findsOneWidget);
    expect(find.text('14'), findsOneWidget);
    expect(find.text('الذهاب: الجولة 1، يستضيفه الصقور'), findsOneWidget);
    expect(find.text('الصقور 7، النسور 5'), findsOneWidget);
    expect(find.text('حُسمت بمجموع الذهاب والإياب'), findsOneWidget);
    expect(find.text('تأهّل مباشرة'), findsOneWidget);
    expect(find.text('لم تُحسم بعد'), findsOneWidget);
  });

  testWidgets('a room with no draw says so', (tester) async {
    await _open(tester, ties: const FriendDuelTiesDto(stageCount: 2));
    expect(find.text('لم تُسحب القرعة بعد.'), findsOneWidget);
  });

  testWidgets('a refused read says why and offers a retry', (tester) async {
    await _open(tester, ties: null);
    expect(find.text('الغرفة غير موجودة.'), findsOneWidget);
    expect(_key('duel.ties.retry'), findsOneWidget);
  });

  testWidgets('the page holds at 360px with text x2', (tester) async {
    await _open(tester, textScale: 2, size: const Size(360, 6000));
    expect(_key('duel.tie.c'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
