/// NK430c, script 430c: a tap on a member's line of the duels standings
/// opens the export sheet for the owner seat alone.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/auth/session_controller.dart';
import 'package:mobile/features/leaderboards/widgets/group_duel_standings_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';
import '../../support/auth_harness.dart' show okMe;

Map<String, Object?> _standings() => GroupDuelStandingsDto(
  cycleNo: 2,
  startsOn: '2026-12-08',
  daysInCycle: 4,
  settledDays: 1,
  isComplete: false,
  rows: <GroupDuelStandingRowDto>[
    GroupDuelStandingRowDto(
      userId: 'u-2',
      name: 'Friend',
      rank: 1,
      played: 1,
      wins: 1,
      draws: 0,
      losses: 0,
      pointsFor: 9,
      leaguePoints: 3,
    ),
  ],
).toJson();

Future<void> _pumpAndTap(WidgetTester tester, {required bool owner}) async {
  final harness = buildAdminHarness((request) async {
    switch (request.url.path) {
      case '/me':
        return okMe(
          AuthenticatedUserDto(
            userId: 'u-1',
            role: owner ? 'admin' : 'user',
            status: 'active',
            isOwner: owner,
          ),
        );
      case '/groups/g-1/duels-standings':
        return okJsonObject(_standings());
    }
    return http.Response('not found', 404);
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
        theme: AppTheme.dark,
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
              const Expanded(
                child: SingleChildScrollView(
                  child: GroupDuelStandingsBoard(
                    groupId: 'g-1',
                    keyPrefix: 'duels',
                    myUserId: 'u-1',
                    embedded: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('duels.item.u-2.name')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the owner opens the export sheet from a line', (tester) async {
    await _pumpAndTap(tester, owner: true);
    expect(
      find.byKey(const Key('admin.playerExport.scope.all')),
      findsOneWidget,
    );
  });

  testWidgets('a non-owner tap opens nothing', (tester) async {
    await _pumpAndTap(tester, owner: false);
    expect(find.byKey(const Key('admin.playerExport.scope.all')), findsNothing);
  });
}
