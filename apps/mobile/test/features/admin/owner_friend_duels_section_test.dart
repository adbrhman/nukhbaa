/// «الغرف» on the owners' page over the real `OwnerFriendDuelsApi` and a
/// fake server.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/admin/screens/sections/owner_friend_duels_section.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

// NKfdl28a
OwnerFriendDuelDto _room(String id, String status) => OwnerFriendDuelDto(
  groupName: 'المكتب',
  duel: FriendDuelDto(
    id: id,
    groupId: 'g-1',
    name: 'غرفة $id',
    size: 10,
    status: status,
    memberCount: 10,
    creatorId: 'u-1',
    creatorName: 'سامي',
    createdAt: '2026-12-01T10:00:00.000Z',
  ),
);

Future<List<String>> _open(
  WidgetTester tester, {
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
      return okJsonObject(<String, Object?>{
        'approved': true,
        'rejected': true,
      });
    }
    return request.url.path == '/owner/friend-duels'
        ? okJsonObject(
            OwnerFriendDuelListDto(
              duels: <OwnerFriendDuelDto>[
                _room('d-1', 'awaiting_approval'),
                _room('d-2', 'running'),
              ],
            ).toJson(),
          )
        : http.Response('not found', 404);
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
        home: const Scaffold(body: OwnerFriendDuelsSection()),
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
  testWidgets('only a waiting room has buttons, and approve asks first', (
    tester,
  ) async {
    final posts = await _open(tester);
    expect(find.byKey(const Key('owner.duels.room.d-2')), findsOneWidget);
    expect(find.byKey(const Key('owner.duels.approve.d-2')), findsNothing);
    await _tap(tester, 'owner.duels.approve.d-1');
    await _tap(tester, 'owner.duels.confirm.back');
    expect(posts, isEmpty);
    await _tap(tester, 'owner.duels.approve.d-1');
    await _tap(tester, 'owner.duels.confirm.ok');
    expect(posts, <String>['/owner/friend-duels/d-1/approve']);
  });

  testWidgets('reject, at 360px with text x2', (tester) async {
    final posts = await _open(
      tester,
      textScale: 2,
      size: const Size(360, 3000),
    );
    await _tap(tester, 'owner.duels.reject.d-1');
    await _tap(tester, 'owner.duels.confirm.ok');
    expect(posts, <String>['/owner/friend-duels/d-1/reject']);
    expect(tester.takeException(), isNull);
  });
}
