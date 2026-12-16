/// Today's duels before they are decided, through the real day board (sqd10m).
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/leaderboards/widgets/group_duel_day_board.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/current_month_fixtures_harness.dart';

void main() {
  testWidgets('today names my opponent and shows no score', (tester) async {
    final harness = buildCurrentMonthFixturesHarness((request) async {
      expect(request.url.queryParameters['upcoming'], '1');
      return okJsonObject(
        GroupDuelDayDto(
          cycleNo: 1,
          rosterSize: 6,
          day: '2026-12-16',
          status: GroupDuelDayDto.statusUpcoming,
          duels: <GroupDuelDayPairDto>[
            GroupDuelDayPairDto(
              first: 'u-1',
              firstName: 'Me',
              firstPoints: 0,
              second: 'u-2',
              secondName: 'Friend',
              secondPoints: 0,
              result: GroupDuelDayPairDto.resultDraw,
            ),
          ],
        ).toJson(),
      );
    });
    addTearDown(harness.dispose);
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
            body: GroupDuelDayBoard(
              groupId: 'g-1',
              day: DateTime(2026, 12, 16),
              firstDay: DateTime(2026, 12, 10),
              lastDay: DateTime(2026, 12, 16),
              keyPrefix: 'duels',
              myUserId: 'u-1',
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(
      tester.widget<Text>(find.byKey(const Key('duels.mine'))).data,
      'خصمك اليوم: Friend',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('duels.duel.u-1.points'))).data,
      'ضد',
    );
    expect(find.byKey(const Key('duels.duel.u-1.result')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
