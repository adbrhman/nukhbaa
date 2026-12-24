/// The admin panel's layout after script 124, through the real hub and the
/// real home section with their reads answered at once: finding a player
/// opens the players page, back from it opens the home page instead of
/// leaving the panel, and the home page's four quick tiles open their
/// sections.
library;

// NKadm02bb
// NKadm02c
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/admin/admin_hub_screen.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/features/admin/screens/sections/admin_home_section.dart';
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

List<Override> _overrides() => <Override>[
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
      today: '2026-09-28',
      weeks: [
        RetentionWeekDto(
          weekStart: '2026-09-28',
          complete: false,
          activeUsers: 0,
          active3Plus: 0,
          leagueActive: 0,
          leagueActive3Plus: 0,
          leagueMembers: 0,
          leagueReturned: null,
        ),
      ],
      cohorts: [],
    ),
  ),
];

Widget _app(Widget home) => ProviderScope(
  overrides: _overrides(),
  child: MaterialApp(
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    locale: const Locale('ar'),
    home: home,
  ),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Finder _title(String text) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(text));

void main() {
  // NKadm06a_t5
  testWidgets('the find-a-player tile opens the players page, and back '
      'returns home', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_app(const AdminHubScreen()));
    await tester.pumpAndSettle();
    final AppLocalizations l10n = AppLocalizations.of(
      tester.element(find.byType(AdminHubScreen)),
    );

    final Finder tile = find.byKey(const Key('admin.dashboard.quick.users'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(_title('اللاعبون والدعم'), findsOneWidget);
    expect(
      find.byKey(const Key('admin.users.predictionSearch.card')),
      findsOneWidget,
    );

    // The system back gesture asks the navigator to pop the panel's route.
    await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
    await tester.pumpAndSettle();

    expect(find.byType(AdminHubScreen), findsOneWidget);
    expect(_title(l10n.adminDashboardTab), findsOneWidget);
    expect(find.byKey(const Key('admin.tabMenu.players')), findsNothing);
  });

  // NKadm04c_11
  testWidgets('the quick tiles open their sections', (tester) async {
    _phone(tester);
    final List<AdminSection> opened = <AdminSection>[];
    await tester.pumpWidget(
      _app(Scaffold(body: AdminHomeSection(onNavigate: opened.add))),
    );
    await tester.pumpAndSettle();

    const List<AdminSection> sections = <AdminSection>[
      AdminSection.fixtures,
      AdminSection.announcements,
      AdminSection.users,
    ];
    for (final AdminSection section in sections) {
      final Finder tile = find.byKey(
        Key('admin.dashboard.quick.${section.name}'),
      );
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pump();
    }

    expect(opened, sections);
    // No owner seat here: no emergency tile.
    expect(find.byKey(const Key('admin.dashboard.quick.owner')), findsNothing);
  });
}
