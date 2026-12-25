/// My Points names the month as the rest of the app does, calls the ratio
/// accuracy, and says "up to the latest scored match" only of a month still
/// running (scr20).
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/history/prediction_history_providers.dart';
import 'package:mobile/features/leaderboards/leaderboards_providers.dart';
import 'package:mobile/features/record/my_points_screen.dart';
import 'package:mobile/features/record/season_record_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

Future<AppLocalizations> _pump(WidgetTester tester, DateTime now) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mySeasonRecordsProvider.overrideWith(
          (ref) async => const <MySeasonRecordDto>[
            MySeasonRecordDto(
              competitionId: 'c-1',
              competitionName: 'Monthly',
              seasonId: 's-10',
              seasonLabel: '10/2026',
              startAt: '2026-09-30T21:00:00.000Z',
              endAt: '2026-10-31T21:00:00.000Z',
              rank: 12,
              totalPoints: 45,
              exactCount: 14,
              settledCount: 110,
            ),
          ],
        ),
        fixtureLeaderboardProvider('s-10').overrideWith(
          (ref) async => const FixtureLeaderboardDto(
            seasonId: 's-10',
            entries: <FixtureLeaderboardEntryDto>[],
          ),
        ),
        myFixturePredictionsProvider.overrideWith(
          (ref) async => const <FixturePredictionDto>[],
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: MyPointsScreen(now: now),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return AppLocalizations.delegate.load(const Locale('ar'));
}

void main() {
  testWidgets('a running month says how far it is counted', (tester) async {
    final AppLocalizations l10n = await _pump(
      tester,
      DateTime.utc(2026, 10, 15),
    );

    expect(find.text('شهر 10'), findsOneWidget);
    expect(find.text('10/2026'), findsNothing);
    expect(find.text('الدقة'), findsOneWidget);
    expect(find.text(l10n.myPointsLatestScored), findsOneWidget);
  });

  testWidgets('a finished month drops that line', (tester) async {
    final AppLocalizations l10n = await _pump(
      tester,
      DateTime.utc(2026, 12, 1),
    );

    expect(find.text('شهر 10'), findsOneWidget);
    expect(find.text(l10n.myPointsLatestScored), findsNothing);
  });
}
