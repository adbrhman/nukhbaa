/// The counts on the admin tabs and beside their sections (2026-10-08): the
/// same numbers as the home page's «يحتاج تدخلك», drawn through the real hub
/// -- the desktop rail and the phone bar -- with the providers overridden.
library;

// NKadm02bb
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/design/app_tokens.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/ui/app_badge.dart';
import 'package:mobile/features/admin/admin_hub_screen.dart';
import 'package:mobile/features/admin/admin_nav_counts.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

import '../../support/auth_harness.dart';

// Over five hours ago with no result: past any live window, whatever the
// hour the suite runs at.
CurrentMonthFixtureItemDto _awaiting(String id) => CurrentMonthFixtureItemDto(
  competitionId: 'c-1',
  competitionName: 'الدوري الإنجليزي',
  seasonLabel: '10/2026',
  fixture: SeasonFixtureCardDto(
    seasonId: 's-10',
    fixtureId: id,
    homeTeam: 'Arsenal',
    awayTeam: 'Chelsea',
    kickoffAt: DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 5))
        .toIso8601String(),
  ),
);

final SeasonDto _sep = SeasonDto(
  id: 's-09',
  competitionId: 'c-1',
  label: '09/2026',
  startAt: DateTime.utc(2026, 8, 31, 21),
  endAt: DateTime.utc(2026, 9, 30, 21),
);

AdminDashboardSnapshot _dashboard(List<CurrentMonthFixtureItemDto> items) =>
    AdminDashboardSnapshot(
      stats: const UserStatsDto(total: 0, active: 0, suspended: 0),
      auditLog: const AuditLogDto(entries: <AuditEntryDto>[]),
      competitions: const <CompetitionDto>[],
      currentMonthFixtures: items,
    );

Future<void> _pumpHub(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // An owner seat: the error log, and so its count, is listed for it alone.
  final AuthHarness harness = buildAuthHarness(
    (request) async => okMe(
      const AuthenticatedUserDto(
        userId: 'u-owner-id',
        role: 'admin',
        status: 'active',
        email: 'owner@example.com',
        isOwner: true,
      ),
    ),
    seedToken: 'admin-jwt',
  );
  addTearDown(harness.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...harness.overrides,
        // NKadm05ab_08: the matches page opens on the fixtures' month picker.
        monthlySeasonsProvider.overrideWith((ref) async => const <SeasonDto>[]),
        adminDashboardProvider.overrideWith(
          (ref) async =>
              _dashboard(<CurrentMonthFixtureItemDto>[_awaiting('f-1')]),
        ),
        adminSupportWaitingProvider.overrideWith((ref) async => 0),
        adminAttentionProvider.overrideWith(
          (ref) async => const AdminAttention(criticalErrors: 3),
        ),
        adminMonthPulseProvider.overrideWith(
          (ref) async => AdminMonthPulse(
            current: null,
            board: null,
            uncrowned: <SeasonDto>[_sep],
          ),
        ),
        adminRetentionProvider.overrideWith(
          (ref) async => const AdminRetentionDto(
            today: '2026-10-08',
            weeks: <RetentionWeekDto>[],
            cohorts: <RetentionCohortDto>[],
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const AdminHubScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

/// The text of the count inside the widget keyed [key], or null.
String? _tabCount(WidgetTester tester, String tab) {
  final Finder badge = find.byKey(Key('admin.tabs.$tab.count'));
  if (badge.evaluate().isEmpty) return null;
  final Finder label = find.descendant(of: badge, matching: find.byType(Text));
  return tester.widget<Text>(label).data;
}

// NKadm09a_16
/// The badge on the tab keyed [tab].
Badge _tabBadge(WidgetTester tester, String tab) =>
    tester.widget<Badge>(find.byKey(Key('admin.tabs.$tab.count')));

/// Each tab's sum, then each section's own count in the tab's list.
Future<void> _expectCounts(WidgetTester tester) async {
  expect(_tabCount(tester, 'home'), isNull);
  expect(_tabCount(tester, 'matches'), '2');
  expect(_tabCount(tester, 'players'), isNull);
  expect(_tabCount(tester, 'owner'), '3');
  // NKadm09a_17: red is the critical errors' alone; the rest is neutral.
  expect(_tabBadge(tester, 'owner').backgroundColor, AppTokens.dark.errorFill);
  expect(
    _tabBadge(tester, 'matches').backgroundColor,
    AppTokens.dark.primaryText,
  );

  // NKadm05ab_06: results are a segment of the matches page.
  await _tap(tester, 'admin.tabs.matches');
  expect(
    find.descendant(
      of: find.byKey(const Key('admin.matches.segment.1')),
      matching: find.text('النتائج 1'),
    ),
    findsOneWidget,
  );

  for (final (String tab, AdminSection section, String count)
      in <(String, AdminSection, String)>[
        ('matches', AdminSection.champions, '1'),
        ('owner', AdminSection.errorLog, '3'),
      ]) {
    await _tap(tester, 'admin.tabs.$tab');
    // NKadm05ab_07
    if (tab == 'matches') await _tap(tester, 'admin.matches.segment.2');
    expect(
      find.descendant(
        of: find.byKey(Key('admin.tabMenu.section.${section.name}')),
        matching: find.text(count),
      ),
      findsOneWidget,
      reason: 'the count on ${section.name}',
    );
  }
  // NKadm09a_18: the last list is the owner's, and its error row is red.
  expect(
    tester
        .widget<AppBadge>(
          find.descendant(
            of: find.byKey(const Key('admin.tabMenu.section.errorLog')),
            matching: find.byType(AppBadge),
          ),
        )
        .tone,
    AppBadgeTone.danger,
  );
}

void main() {
  test('adminNavCounts: only what waits, nothing for a missing source', () {
    final DateTime now = DateTime.now();
    expect(
      adminNavCounts(
        dashboard: _dashboard(<CurrentMonthFixtureItemDto>[
          _awaiting('a'),
          _awaiting('b'),
        ]),
        attention: const AdminAttention(criticalErrors: 4),
        month: const AdminMonthPulse(
          current: null,
          board: null,
          uncrowned: <SeasonDto>[],
        ),
        now: now,
      ),
      <AdminSection, int>{
        AdminSection.resultsScoring: 2,
        AdminSection.errorLog: 4,
      },
    );
    expect(
      adminNavCounts(dashboard: null, attention: null, month: null, now: now),
      isEmpty,
    );
    // Players' conversations waiting for an admin (script 167); none, or a
    // failed read, is no count.
    expect(
      adminNavCounts(
        dashboard: null,
        attention: null,
        month: null,
        now: now,
        supportWaiting: 3,
      ),
      <AdminSection, int>{AdminSection.support: 3},
    );
    expect(
      adminNavCounts(
        dashboard: null,
        attention: null,
        month: null,
        now: now,
        supportWaiting: 0,
      ),
      isEmpty,
    );
    // A failed attention read is null counts: no badge, not a zero badge.
    expect(
      adminNavCounts(
        dashboard: null,
        attention: const AdminAttention(criticalErrors: null),
        month: null,
        now: now,
      ),
      isEmpty,
    );
  });

  testWidgets('the desktop rail counts what the home page lists', (
    tester,
  ) async {
    // Tall: the whole home page and each tab's list are built.
    await _pumpHub(tester, const Size(1280, 6000));
    await _tap(tester, 'admin.tabs.home');

    // The home page's rows carry the same numbers.
    for (final (String key, String count) in <(String, String)>[
      ('admin.dashboard.attention.results', '1'),
      ('admin.dashboard.attention.errors', '3'),
      ('admin.dashboard.attention.crowning', '1'),
    ]) {
      expect(
        find.descendant(of: find.byKey(Key(key)), matching: find.text(count)),
        findsOneWidget,
        reason: key,
      );
    }
    await _expectCounts(tester);
  });

  testWidgets('the phone bar shows the same counts', (tester) async {
    await _pumpHub(tester, const Size(360, 6000));

    await _expectCounts(tester);
  });
}
