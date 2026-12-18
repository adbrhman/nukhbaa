/// NK430, script 430b: the export item of the player menu shows to the
/// owner seat alone.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/moderation/blocked_players.dart';
import 'package:mobile/features/moderation/player_menu_button.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/auth_harness.dart' show okMe;

Future<void> _openMenu(WidgetTester tester, {required bool owner}) async {
  final harness = buildAdminHarness(
    (request) async => request.url.path == '/me'
        ? okMe(
            AuthenticatedUserDto(
              userId: 'u-1',
              role: owner ? 'admin' : 'user',
              status: 'active',
              isOwner: owner,
            ),
          )
        : http.Response('not found', 404),
  );
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        blockedPlayersStoreProvider.overrideWithValue(
          InMemoryBlockedPlayersStore(),
        ),
      ],
      child: MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        locale: const Locale('ar'),
        home: Scaffold(
          body: Column(
            children: [
              // Loads the session before the tap, as the running app has.
              Consumer(
                builder: (context, ref, _) {
                  ref.watch(sessionControllerProvider);
                  return const SizedBox.shrink();
                },
              ),
              const PlayerMenuButton(displayName: 'Sara', participantId: 'p-1'),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('player.menu.p-1')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the owner sees the export item', (tester) async {
    await _openMenu(tester, owner: true);
    expect(find.byKey(const Key('playerActions.export')), findsOneWidget);
    expect(find.byKey(const Key('playerActions.report')), findsOneWidget);
  });

  testWidgets('a non-owner does not see it', (tester) async {
    await _openMenu(tester, owner: false);
    expect(find.byKey(const Key('playerActions.export')), findsNothing);
    expect(find.byKey(const Key('playerActions.report')), findsOneWidget);
  });
}
