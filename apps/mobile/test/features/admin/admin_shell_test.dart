library;

// NKadm02c
import 'dart:async';

// NKadm02bb
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:contracts/contracts.dart';
// NKadm07a_t1
import 'package:intl/intl.dart' as intl;
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/features/admin/admin_hub_screen.dart';
import 'package:mobile/features/admin/screens/admin_matches_page.dart';
import 'package:mobile/features/admin/admin_providers.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_support_providers.dart';
import 'package:mobile/features/admin/admin_tabs.dart';
import 'package:mobile/features/admin/widgets/admin_tab_nav.dart';
import 'package:mobile/features/competition/competition_providers.dart';
import 'package:mobile/l10n/app_localizations.dart';

Widget _host({double scale = 1, Widget home = const AdminHubScreen()}) =>
    ProviderScope(
      overrides: [
        // "سجل النقاط" opens on a month picker (batch 146b); the host answers
        // at once, as the other reads here do, so the screen settles.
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
      ],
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
        home: home,
      ),
    );

Finder _tab(AdminTab tab) => find.byKey(Key('admin.tabs.${tab.name}'));

Finder _row(AdminSection section) =>
    find.byKey(Key('admin.tabMenu.section.${section.name}'));

Finder _title(String text) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(text));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The scroll offset of the list keyed [key].
double _offset(WidgetTester tester, String key) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

Future<void> _back(WidgetTester tester) async {
  await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
  await tester.pumpAndSettle();
}

void _phone(WidgetTester tester, {double height = 800}) {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('AdminHubScreen navigation', () {
    testWidgets('wide: the side rail opens a tab, then one of its sections', (
      tester,
    ) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      expect(find.byType(AdminSideRail), findsOneWidget);
      expect(find.byType(AdminBottomBar), findsNothing);
      expect(find.byType(Drawer), findsNothing);

      await _tap(tester, _tab(AdminTab.players));
      // NKadm06a_t3
      expect(
        find.byKey(const Key('admin.users.predictionSearch.card')),
        findsOneWidget,
      );
      await tester.ensureVisible(_row(AdminSection.ledger));
      await _tap(tester, _row(AdminSection.ledger));
      expect(_title('سجل النقاط'), findsOneWidget);

      // The current tab again is the way back to its list.
      await _tap(tester, _tab(AdminTab.players));
      expect(find.byKey(const Key('admin.tabMenu.players')), findsOneWidget);
    });

    testWidgets('phone: the bottom bar and no menu; back goes home', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      // NKadm07a_t0

      expect(find.byType(AdminBottomBar), findsOneWidget);
      expect(find.byType(AdminSideRail), findsNothing);
      expect(find.byIcon(Icons.menu), findsNothing);
      expect(_title('إدارة النخبة'), findsOneWidget);

      await _tap(tester, _tab(AdminTab.matches));
      expect(_title(AdminTab.matches.label), findsOneWidget);

      await _back(tester);
      expect(_title('إدارة النخبة'), findsOneWidget);
      expect(find.byKey(const Key('admin.tabMenu.matches')), findsNothing);
    });

    testWidgets('back: a section, its tab, the home page, then out', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(_host(home: const Scaffold()));
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push<void>(
              MaterialPageRoute<void>(builder: (_) => const AdminHubScreen()),
            ),
      );
      await tester.pumpAndSettle();
      // NKadm07a_t0

      await _tap(tester, _tab(AdminTab.players));
      // NKadm06a_t4
      await tester.ensureVisible(_row(AdminSection.ledger));
      await _tap(tester, _row(AdminSection.ledger));
      expect(_title('سجل النقاط'), findsOneWidget);

      await _back(tester);
      expect(_title(AdminTab.players.label), findsOneWidget);
      expect(find.byKey(const Key('admin.tabMenu.players')), findsOneWidget);

      await _back(tester);
      expect(_title('إدارة النخبة'), findsOneWidget);

      await _back(tester);
      expect(find.byType(AdminHubScreen), findsNothing);
    });

    // NKadm07a_t2
    testWidgets('the home bar names the panel and the Riyadh day', (
      tester,
    ) async {
      _phone(tester);
      // 22:00 UTC on the 24th is already the 25th in Riyadh.
      await tester.pumpWidget(
        _host(
          scale: 2,
          home: AdminHubScreen(now: () => DateTime.utc(2026, 12, 24, 22)),
        ),
      );
      await tester.pumpAndSettle();
      final Finder head = find.byKey(const Key('admin.hub.homeTitle'));
      final String locale = Localizations.localeOf(
        tester.element(head),
      ).toString();
      final String day = intl.DateFormat(
        'EEEE d MMMM',
        locale,
      ).format(DateTime.utc(2026, 12, 25));

      expect(_title('إدارة النخبة'), findsOneWidget);
      expect(_title(day), findsOneWidget);
      expect(tester.getSize(head).height, lessThanOrEqualTo(kToolbarHeight));
      expect(tester.takeException(), isNull);

      await _tap(tester, _tab(AdminTab.matches));
      expect(head, findsNothing);
      expect(_title(AdminTab.matches.label), findsOneWidget);
    });

    testWidgets('each tab keeps its scroll', (tester) async {
      // Short enough that the home page and the matches list both scroll.
      _phone(tester, height: 360);
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      const String home = 'admin.dashboard.scroll';
      const String matches = 'admin.tabMenu.matches';

      await tester.drag(find.byKey(const Key(home)), const Offset(0, -200));
      await tester.pumpAndSettle();
      final double homeOffset = _offset(tester, home);
      expect(homeOffset, greaterThan(0));

      await _tap(tester, _tab(AdminTab.matches));
      // NKadm05ab_04: the competitions segment holds the tab's list.
      await _tap(tester, find.byKey(const Key('admin.matches.segment.2')));
      expect(_offset(tester, matches), 0);
      await tester.drag(find.byKey(const Key(matches)), const Offset(0, -200));
      await tester.pumpAndSettle();
      final double matchesOffset = _offset(tester, matches);
      expect(matchesOffset, greaterThan(0));

      await _tap(tester, _tab(AdminTab.home));
      expect(_offset(tester, home), homeOffset);

      await _tap(tester, _tab(AdminTab.matches));
      expect(_offset(tester, matches), matchesOffset);
    });

    testWidgets('phone at text x2: every tab lists all its sections', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(_host(scale: 2));
      await tester.pumpAndSettle();

      for (final AdminTab tab in adminTabs(owner: false)) {
        if (tab == AdminTab.home) continue;
        await _tap(tester, _tab(tab));
        // NKadm05ab_05
        if (tab == AdminTab.matches) {
          await _tap(tester, find.byKey(const Key('admin.matches.segment.2')));
        }
        // NKadm06a_t6
        for (final AdminSection section
            in tab == AdminTab.matches
                ? adminCompetitionSections
                : adminTabSections(tab, owner: false)) {
          // Finding a player is the players page itself, not one of its rows.
          if (section == AdminSection.users) continue;
          await tester.scrollUntilVisible(
            _row(section),
            100,
            // The page's own scrollable comes first; the search field of
            // the players page holds another.
            scrollable: find
                .descendant(
                  of: find.byKey(Key('admin.tabMenu.${tab.name}')),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(_row(section), findsOneWidget);
        }
        if (tab == AdminTab.players) {
          for (final String name in <String>['names', 'devices', 'new']) {
            final Finder row = find.byKey(Key('admin.players.row.$name'));
            await tester.ensureVisible(row);
            await tester.pumpAndSettle();
            expect(row, findsOneWidget);
          }
        }
        expect(tester.takeException(), isNull, reason: tab.name);
      }
    });
  });
}
