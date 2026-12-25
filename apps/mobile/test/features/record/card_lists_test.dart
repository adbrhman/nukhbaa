/// Rows that are cards are parted by space, never by a line across the
/// screen (scr19): the record pages and the leagues list.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/groups/groups_providers.dart';
import 'package:mobile/features/groups/my_groups_screen.dart';
import 'package:mobile/features/record/my_seasons_screen.dart';
import 'package:mobile/features/record/season_record_providers.dart';
import 'package:mobile/features/record/season_record_screen.dart';
import 'package:mobile/l10n/app_localizations.dart';

MySeasonRecordDto _record(String id, String label, String startAt) =>
    MySeasonRecordDto(
      competitionId: 'c-1',
      competitionName: 'Monthly',
      seasonId: id,
      seasonLabel: label,
      startAt: startAt,
      endAt: startAt,
      rank: 4,
      totalPoints: 45,
      entryCount: 20,
      exactCount: 5,
      settledCount: 20,
    );

MyGroupEntryDto _entry(String id, String name) => MyGroupEntryDto(
  group: GroupDto(
    id: id,
    name: name,
    ownerId: 'u-1',
    inviteCode: 'ABCD23EFGH',
    createdAt: '2026-10-01T00:00:00.000Z',
    memberCount: 4,
  ),
  role: 'member',
  joinedAt: '2026-10-01T00:00:00.000Z',
);

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mySeasonRecordsProvider.overrideWith(
          (ref) async => <MySeasonRecordDto>[
            _record('s-1', '10/2025', '2025-10-01T00:00:00.000Z'),
            _record('s-2', '10/2026', '2026-10-01T00:00:00.000Z'),
          ],
        ),
        myGroupsProvider.overrideWith(
          (ref) async => MyGroupsDto(
            groups: <MyGroupEntryDto>[
              _entry('g-1', 'First'),
              _entry('g-2', 'Second'),
            ],
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the season record draws no line between cards', (tester) async {
    await _pump(tester, const SeasonRecordScreen());

    expect(find.byKey(const Key('seasonRecord.item.s-2')), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('my seasons draws no line between cards', (tester) async {
    await _pump(tester, const MySeasonsScreen());

    expect(find.byKey(const Key('mySeasons.item.2025/26')), findsOneWidget);
    expect(find.byKey(const Key('mySeasons.item.2026/27')), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('my leagues draws no line between cards', (tester) async {
    await _pump(tester, const MyGroupsScreen());

    expect(find.text('Second'), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
  });
}
