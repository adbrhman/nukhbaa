/// A team room's page over the real `FriendDuelsApi` and a fake server.
library;

import 'dart:convert';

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

// NKtmd11b
/// Two teams of six; one team is open, led by [leader]. `u-1` owns the room.
FriendDuelSheetDto _room(String leader) => FriendDuelSheetDto(
  duel: const FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الفرق',
    size: 12,
    status: 'gathering',
    memberCount: 1,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
    isMember: false,
    mode: FriendDuelDto.modeTeams,
    teamSize: 6,
  ),
  members: <FriendDuelMemberDto>[
    FriendDuelMemberDto(
      userId: leader,
      displayName: 'نورة',
      isCreator: leader == 'u-1',
      teamId: 't-1',
    ),
  ],
  teams: <FriendDuelTeamDto>[
    FriendDuelTeamDto(id: 't-1', name: 'الصقور', leaderId: leader),
  ],
);

/// Opens the room as [me] and returns what the app posted.
Future<List<http.Request>> _open(
  WidgetTester tester, {
  required String me,
  String leader = 'u-1',
  String? refusal,
  double textScale = 1,
  Size size = const Size(400, 2000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<http.Request> posts = <http.Request>[];
  final harness = buildCurrentMonthFixturesHarness((request) async {
    if (request.method == 'POST') {
      posts.add(request);
      return refusal == null
          ? okJsonObject(<String, Object?>{
              'id': 't-2',
              'name': 'النمور',
              'leader_id': me,
            })
          : errorEnvelope(409, refusal, 'Refused');
    }
    return request.url.path == '/groups/g-1/duels/d-1'
        ? okJsonObject(_room(leader).toJson())
        : http.Response('not found', 404);
  });
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        sessionControllerProvider.overrideWithBuild(
          (ref, notifier) => SessionAuthenticated(
            AuthenticatedUserDto(userId: me, role: 'user', status: 'active'),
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
  return posts;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _openTeam(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const Key('duel.team.open')));
  await _settle(tester);
  await tester.enterText(find.byKey(const Key('duel.team.name')), name);
  await tester.tap(find.byKey(const Key('duel.team.save')));
  await _settle(tester);
}

void main() {
  testWidgets('the reader\'s own team is framed and named', (tester) async {
    await _open(tester, me: 'u-1');
    expect(find.byKey(const Key('duel.team.t-1.mine')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a team the reader is not in carries no mark', (tester) async {
    await _open(tester, me: 'u-9');
    expect(find.byKey(const Key('duel.team.t-1')), findsOneWidget);
    expect(find.byKey(const Key('duel.team.t-1.mine')), findsNothing);
  });

  testWidgets('a team room shows its teams and opens one', (tester) async {
    final posts = await _open(tester, me: 'u-9');
    expect(find.byKey(const Key('duel.team.t-1')), findsOneWidget);
    expect(find.byKey(const Key('duel.member.u-1')), findsOneWidget);
    expect(find.byKey(const Key('duel.join')), findsNothing);
    expect(find.byKey(const Key('duel.cancel')), findsNothing);
    await _openTeam(tester, 'النمور');
    expect(posts.single.url.path, '/groups/g-1/duels/d-1/teams');
    expect(jsonDecode(posts.single.body), <String, Object?>{'name': 'النمور'});
  });

  testWidgets('the organizer, not yet seated, may open and cancel', (
    tester,
  ) async {
    await _open(tester, me: 'u-1', leader: 'u-2');
    expect(find.byKey(const Key('duel.team.open')), findsOneWidget);
    expect(find.byKey(const Key('duel.cancel')), findsOneWidget);
    expect(find.byKey(const Key('duel.leave')), findsNothing);
  });

  testWidgets('the last team is kept for the organizer', (tester) async {
    await _open(tester, me: 'u-9', leader: 'u-2');
    expect(find.byKey(const Key('duel.team.reserved')), findsOneWidget);
    expect(find.byKey(const Key('duel.team.open')), findsNothing);
  });

  testWidgets('a refused name is said in words', (tester) async {
    await _open(tester, me: 'u-9', refusal: 'friend_duel.team_name_taken');
    await _openTeam(tester, 'الصقور');
    expect(find.text('في الغرفة فريق بهذا الاسم.'), findsOneWidget);
  });

  testWidgets('the team room holds at 360px with text x2', (tester) async {
    await _open(tester, me: 'u-9', textScale: 2, size: const Size(360, 4000));
    expect(find.byKey(const Key('duel.member.u-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
