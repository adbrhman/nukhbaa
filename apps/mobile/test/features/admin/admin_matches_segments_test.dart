// NKadm05ab
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/admin_hub_screen.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/features/admin/screens/admin_matches_page.dart';
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/admin_harness.dart';

Future<void> _pump(
  WidgetTester tester, {
  double scale = 1,
  AdminSection? initialSection,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final AdminHarness harness = buildAdminHarness(
    (request) async => errorEnvelope(404, 'x.not_found', 'no'),
  );
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        monthlySeasonsProvider.overrideWith((ref) async => const <SeasonDto>[]),
        adminDashboardProvider.overrideWith(
          (ref) async => const AdminDashboardSnapshot(
            stats: UserStatsDto(total: 0, active: 0, suspended: 0),
            auditLog: AuditLogDto(entries: []),
            competitions: [],
            currentMonthFixtures: [],
          ),
        ),
        adminSupportWaitingProvider.overrideWith((ref) async => 0),
        adminAttentionProvider.overrideWith(
          (ref) async => const AdminAttention(criticalErrors: 0),
        ),
        adminMonthPulseProvider.overrideWith(
          (ref) async =>
              const AdminMonthPulse(current: null, board: null, uncrowned: []),
        ),
        adminRetentionProvider.overrideWith(
          (ref) async => const AdminRetentionDto(
            today: '2026-12-25',
            weeks: [],
            cohorts: [],
          ),
        ),
      ],
      retry: (retryCount, error) => null,
      child: MaterialApp(
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: AdminHubScreen(initialSection: initialSection),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
  await tester.pumpAndSettle();
}

const String _add = 'admin.matches.add';
// NKadm05bb_09
const String _results = 'admin.results.page';
const String _list = 'admin.tabMenu.matches';

void main() {
  testWidgets('phone at text x2: three segments, nothing lost', (tester) async {
    await _pump(tester, scale: 2);
    await _tap(tester, 'admin.tabs.matches');

    expect(find.byKey(const Key(_add)), findsOneWidget);
    expect(find.byKey(const Key(_list)), findsNothing);

    await _tap(tester, 'admin.matches.segment.1');
    expect(find.byKey(const Key(_results)), findsOneWidget);
    expect(find.byKey(const Key(_add)), findsNothing);

    await _tap(tester, 'admin.matches.segment.2');
    for (final AdminSection section in adminCompetitionSections) {
      final Finder row = find.byKey(
        Key('admin.tabMenu.section.${section.name}'),
      );
      await tester.scrollUntilVisible(
        row,
        100,
        scrollable: find.descendant(
          of: find.byKey(const Key(_list)),
          matching: find.byType(Scrollable),
        ),
      );
      expect(row, findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('back from a competitions row returns to its segment', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, 'admin.tabs.matches');
    await _tap(tester, 'admin.matches.segment.2');
    await _tap(tester, 'admin.tabMenu.section.monthlyCompetitions');
    expect(find.byKey(const Key(_list)), findsNothing);

    await _back(tester);
    expect(find.byKey(const Key(_list)), findsOneWidget);

    await _back(tester);
    expect(find.byKey(const Key('admin.matches.segment.0')), findsNothing);
  });

  testWidgets('opening results lands on its segment', (tester) async {
    await _pump(tester, initialSection: AdminSection.resultsScoring);

    expect(find.byKey(const Key(_results)), findsOneWidget);
    expect(find.byKey(const Key('admin.matches.segment.1')), findsOneWidget);

    await _back(tester);
    expect(find.byKey(const Key(_results)), findsNothing);
  });
}
