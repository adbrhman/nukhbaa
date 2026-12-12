/// The room's buttons over the real `FriendDuelsApi` and a fake server.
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

// NKfdl27d
FriendDuelSheetDto _room({required bool member}) => FriendDuelSheetDto(
  duel: FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'غرفة الأصدقاء',
    size: 10,
    status: 'gathering',
    memberCount: 2,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
    isMember: member,
  ),
  members: const <FriendDuelMemberDto>[
    FriendDuelMemberDto(userId: 'u-1', displayName: 'سامي', isCreator: true),
  ],
);

/// Opens the room as [me] and returns the paths the app posted to.
Future<List<String>> _open(
  WidgetTester tester, {
  required String me,
  required bool member,
  double textScale = 1,
  Size size = const Size(400, 2000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final List<String> posts = <String>[];
  final harness = buildCurrentMonthFixturesHarness((request) async {
    if (request.method == 'POST') {
      posts.add(request.url.path);
      if (request.url.path.endsWith('/join')) {
        return okJsonObject(_room(member: true).toJson());
      }
      return okJsonObject(<String, Object?>{'left': true, 'cancelled': true});
    }
    return request.url.path == '/groups/g-1/duels/d-1'
        ? okJsonObject(_room(member: member).toJson())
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

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await _settle(tester);
}

void main() {
  testWidgets('a player outside the room joins it', (tester) async {
    final posts = await _open(tester, me: 'u-9', member: false);
    expect(find.byKey(const Key('duel.leave')), findsNothing);
    await _tap(tester, 'duel.join');
    expect(posts, <String>['/groups/g-1/duels/d-1/join']);
  });

  testWidgets('a member leaves only after saying yes', (tester) async {
    final posts = await _open(tester, me: 'u-2', member: true);
    expect(find.byKey(const Key('duel.cancel')), findsNothing);
    await _tap(tester, 'duel.leave');
    await _tap(tester, 'duel.confirm.back');
    expect(posts, isEmpty);
    await _tap(tester, 'duel.leave');
    await _tap(tester, 'duel.confirm.ok');
    expect(posts, <String>['/groups/g-1/duels/d-1/leave']);
  });

  testWidgets('the creator cancels, at 360px with text x2', (tester) async {
    final posts = await _open(
      tester,
      me: 'u-1',
      member: true,
      textScale: 2,
      size: const Size(360, 3000),
    );
    expect(find.byKey(const Key('duel.leave')), findsNothing);
    await _tap(tester, 'duel.cancel');
    await _tap(tester, 'duel.confirm.ok');
    expect(posts, <String>['/groups/g-1/duels/d-1/cancel']);
    expect(tester.takeException(), isNull);
  });
}
