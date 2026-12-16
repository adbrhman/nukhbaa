/// A team's buttons over the real `FriendDuelsApi` and a fake server.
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

// NKtmd11c
const String _members = '/groups/g-1/duels/d-1/teams/t-1/members';

/// One team of six led by `u-2`, with `u-3` in it. `u-1` owns the room.
FriendDuelSheetDto _room(String status) => FriendDuelSheetDto(
  duel: FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الفرق',
    size: 12,
    status: status,
    memberCount: 2,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
    mode: FriendDuelDto.modeTeams,
    teamSize: 6,
  ),
  members: const <FriendDuelMemberDto>[
    FriendDuelMemberDto(
      userId: 'u-2',
      displayName: 'نورة',
      isCreator: false,
      teamId: 't-1',
    ),
    FriendDuelMemberDto(
      userId: 'u-3',
      displayName: 'خالد',
      isCreator: false,
      teamId: 't-1',
    ),
  ],
  teams: const <FriendDuelTeamDto>[
    FriendDuelTeamDto(id: 't-1', name: 'الصقور', leaderId: 'u-2'),
  ],
);

const GroupMembersDto _league = GroupMembersDto(
  groupId: 'g-1',
  members: <GroupMembershipDto>[
    GroupMembershipDto(
      id: 'm-1',
      groupId: 'g-1',
      userId: 'u-1',
      role: 'owner',
      joinedAt: '2026-12-01T10:00:00.000Z',
      displayName: 'سامي',
    ),
    GroupMembershipDto(
      id: 'm-4',
      groupId: 'g-1',
      userId: 'u-4',
      role: 'member',
      joinedAt: '2026-12-01T10:00:00.000Z',
      displayName: 'ريم',
    ),
  ],
);

/// Opens the room as [me] and returns the commands the app sent.
Future<List<http.Request>> _open(
  WidgetTester tester, {
  required String me,
  String status = 'gathering',
  String? refusal,
  double textScale = 1,
  Size size = const Size(400, 2000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<http.Request> sent = <http.Request>[];
  final harness = buildCurrentMonthFixturesHarness((request) async {
    if (request.method != 'GET') {
      sent.add(request);
      return refusal == null
          ? okJsonObject(<String, Object?>{'added': true, 'removed': true})
          : errorEnvelope(409, refusal, 'Refused');
    }
    return switch (request.url.path) {
      '/groups/g-1/duels/d-1' => okJsonObject(_room(status).toJson()),
      '/groups/g-1/members' => okJsonObject(_league.toJson()),
      _ => http.Response('not found', 404),
    };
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
  return sent;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await _settle(tester);
}

void main() {
  testWidgets('the leader adds a member who has no seat', (tester) async {
    final sent = await _open(tester, me: 'u-2');
    expect(find.byKey(const Key('duel.team.leave')), findsNothing);
    await _tap(tester, 'duel.team.add');
    expect(find.byKey(const Key('duel.pick.u-1')), findsNothing);
    await _tap(tester, 'duel.pick.u-4');
    expect(sent.single.url.path, _members);
    expect(jsonDecode(sent.single.body), <String, Object?>{'user_id': 'u-4'});
  });

  testWidgets('a taken player is said of him, not of the leader', (
    tester,
  ) async {
    await _open(tester, me: 'u-2', refusal: 'friend_duel.already_member');
    await _tap(tester, 'duel.team.add');
    await _tap(tester, 'duel.pick.u-4');
    expect(find.text('هذا اللاعب في فريق بالغرفة.'), findsOneWidget);
  });

  testWidgets('the leader removes a player only after saying yes', (
    tester,
  ) async {
    final sent = await _open(tester, me: 'u-2', status: 'awaiting_approval');
    expect(find.byKey(const Key('duel.team.add')), findsNothing);
    expect(find.byKey(const Key('duel.team.remove.u-2')), findsNothing);
    expect(find.text('أزل'), findsOneWidget);
    await _tap(tester, 'duel.team.remove.u-3');
    await _tap(tester, 'duel.confirm.back');
    expect(sent, isEmpty);
    await _tap(tester, 'duel.team.remove.u-3');
    await _tap(tester, 'duel.confirm.ok');
    expect(sent.single.method, 'DELETE');
    expect(sent.single.url.path, '$_members/u-3');
  });

  testWidgets('a player leaves his team', (tester) async {
    final sent = await _open(tester, me: 'u-3');
    expect(find.byKey(const Key('duel.team.add')), findsNothing);
    expect(find.byKey(const Key('duel.team.remove.u-3')), findsNothing);
    await _tap(tester, 'duel.team.leave');
    await _tap(tester, 'duel.confirm.ok');
    expect(sent.single.url.path, '$_members/u-3');
  });

  // NKdfx01t
  testWidgets('the last button scrolls clear of the system bar', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 48);
    await _open(tester, me: 'u-3');
    final ListView list = tester.widget<ListView>(find.byType(ListView));
    expect((list.padding! as EdgeInsets).bottom, greaterThanOrEqualTo(48));
  });

  testWidgets('a closed room has no team buttons', (tester) async {
    await _open(tester, me: 'u-2', status: 'cancelled');
    expect(find.byKey(const Key('duel.team.add')), findsNothing);
    expect(find.byKey(const Key('duel.team.remove.u-3')), findsNothing);
  });

  testWidgets('the leader view holds at 360px with text x2', (tester) async {
    await _open(tester, me: 'u-2', textScale: 2, size: const Size(360, 4000));
    expect(find.byKey(const Key('duel.team.add')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
