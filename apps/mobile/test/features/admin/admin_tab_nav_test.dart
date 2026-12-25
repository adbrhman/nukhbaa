/// The panel's navigation parts (NKadm02ba): the bar by role, the counts
/// per tab, the side rail, the section list, and a 360px phone at text x2.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/design/app_tokens.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/ui/app_badge.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_tabs.dart';
import 'package:mobile/features/admin/widgets/admin_tab_nav.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Widget body,
  Widget? bar,
  Size size = const Size(360, 800),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(body: body, bottomNavigationBar: bar),
    ),
  );
}

Finder _tab(AdminTab tab) => find.byKey(Key('admin.tabs.${tab.name}'));

Finder _row(AdminSection section) =>
    find.byKey(Key('admin.tabMenu.section.${section.name}'));

void main() {
  test('a tab counts its sections, and only those the role has', () {
    const Map<AdminSection, int> counts = <AdminSection, int>{
      AdminSection.resultsScoring: 2,
      AdminSection.champions: 1,
      AdminSection.support: 4,
      AdminSection.errorLog: 7,
    };

    final Map<AdminTab, int> owner = adminTabCounts(counts, owner: true);
    expect(owner[AdminTab.matches], 3);
    expect(owner[AdminTab.players], 4);
    expect(owner[AdminTab.owner], 7);

    final Map<AdminTab, int> other = adminTabCounts(counts, owner: false);
    expect(other[AdminTab.system], 0);
    expect(other.containsKey(AdminTab.owner), isFalse);
  });

  testWidgets('the bar shows the role its four tabs and reports a tap', (
    tester,
  ) async {
    final List<AdminTab> tapped = <AdminTab>[];
    await _pump(
      tester,
      body: const SizedBox.expand(),
      bar: AdminBottomBar(
        selected: AdminTab.home,
        owner: false,
        counts: const <AdminSection, int>{AdminSection.support: 120},
        onSelect: tapped.add,
      ),
    );

    for (final AdminTab tab in adminTabs(owner: false)) {
      expect(_tab(tab), findsOneWidget);
    }
    expect(_tab(AdminTab.owner), findsNothing);
    expect(find.text('99+'), findsOneWidget);
    expect(
      tester.getSemantics(_tab(AdminTab.home)),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );

    await tester.tap(_tab(AdminTab.matches));
    expect(tapped, <AdminTab>[AdminTab.matches]);
  });

  testWidgets('the bar fits a 360px phone at text x2', (tester) async {
    await _pump(
      tester,
      scale: 2,
      body: const SizedBox.expand(),
      bar: AdminBottomBar(
        selected: AdminTab.players,
        owner: true,
        counts: const <AdminSection, int>{
          AdminSection.resultsScoring: 3,
          AdminSection.errorLog: 12,
        },
        onSelect: (_) {},
      ),
    );

    expect(tester.takeException(), isNull);
    for (final AdminTab tab in adminTabs(owner: true)) {
      final Size cell = tester.getSize(_tab(tab));
      expect(cell.width, 90);
      expect(cell.height, greaterThanOrEqualTo(64));
    }
  });

  testWidgets('the rail stacks the tabs and scrolls on a short window', (
    tester,
  ) async {
    final List<AdminTab> tapped = <AdminTab>[];
    await _pump(
      tester,
      size: const Size(1000, 240),
      scale: 2,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AdminSideRail(
            selected: AdminTab.home,
            owner: true,
            onSelect: tapped.add,
          ),
          const Expanded(child: SizedBox.shrink()),
        ],
      ),
    );

    expect(tester.takeException(), isNull);
    expect(
      tester.getCenter(_tab(AdminTab.home)).dy,
      lessThan(tester.getCenter(_tab(AdminTab.matches)).dy),
    );
    await tester.ensureVisible(_tab(AdminTab.owner));
    await tester.pumpAndSettle();
    await tester.tap(_tab(AdminTab.owner));
    expect(tapped, <AdminTab>[AdminTab.owner]);
  });

  testWidgets('a tab lists its own sections and opens the one tapped', (
    tester,
  ) async {
    final List<AdminSection> opened = <AdminSection>[];
    await _pump(
      tester,
      // Tall enough for every row to be built.
      size: const Size(360, 2000),
      body: AdminTabMenu(
        tab: AdminTab.matches,
        owner: false,
        labelOf: (AdminSection section) => section.name,
        counts: const <AdminSection, int>{AdminSection.resultsScoring: 5},
        onOpen: opened.add,
      ),
    );

    for (final AdminSection section in adminTabSections(
      AdminTab.matches,
      owner: false,
    )) {
      expect(_row(section), findsOneWidget);
    }
    expect(_row(AdminSection.support), findsNothing);
    expect(
      find.descendant(
        of: _row(AdminSection.resultsScoring),
        matching: find.text('5'),
      ),
      findsOneWidget,
    );

    await tester.tap(_row(AdminSection.h2hLeague));
    expect(opened, <AdminSection>[AdminSection.h2hLeague]);
  });

  // NKadm09a_13
  test('the critical part of a tab is the error log alone', () {
    const Map<AdminSection, int> counts = <AdminSection, int>{
      AdminSection.resultsScoring: 2,
      AdminSection.support: 4,
      AdminSection.errorLog: 7,
    };

    expect(adminCriticalSections, <AdminSection>{AdminSection.errorLog});
    final Map<AdminTab, int> owner = adminTabCriticalCounts(
      counts,
      owner: true,
    );
    expect(owner[AdminTab.owner], 7);
    expect(owner[AdminTab.matches], 0);
    expect(owner[AdminTab.players], 0);

    final Map<AdminTab, int> other = adminTabCriticalCounts(
      counts,
      owner: false,
    );
    expect(other[AdminTab.system], 0);
    expect(other.containsKey(AdminTab.owner), isFalse);
  });

  testWidgets('only the critical errors are counted in red', (tester) async {
    await _pump(
      tester,
      body: const SizedBox.expand(),
      bar: AdminBottomBar(
        selected: AdminTab.home,
        owner: true,
        counts: const <AdminSection, int>{
          AdminSection.resultsScoring: 2,
          AdminSection.support: 4,
          AdminSection.errorLog: 7,
        },
        onSelect: (_) {},
      ),
    );

    Badge badge(AdminTab tab) =>
        tester.widget<Badge>(find.byKey(Key('admin.tabs.${tab.name}.count')));
    final ColorScheme scheme = AppTheme.dark.colorScheme;
    expect(badge(AdminTab.owner).backgroundColor, AppTokens.dark.errorFill);
    expect(badge(AdminTab.owner).textColor, scheme.onError);
    for (final AdminTab tab in <AdminTab>[AdminTab.matches, AdminTab.players]) {
      expect(
        badge(tab).backgroundColor,
        AppTokens.dark.primaryText,
        reason: tab.name,
      );
    }
    // Told in words as well: the colour is not the only sign.
    expect(tester.getSemantics(_tab(AdminTab.owner)).label, contains('حرجة'));
    expect(
      tester.getSemantics(_tab(AdminTab.matches)).label,
      isNot(contains('حرجة')),
    );
  });

  testWidgets(
    'a critical count in a tab list is red, the others stay neutral',
    (tester) async {
      await _pump(
        tester,
        size: const Size(360, 2000),
        body: AdminTabMenu(
          tab: AdminTab.owner,
          owner: true,
          labelOf: (AdminSection section) => section.name,
          counts: const <AdminSection, int>{AdminSection.errorLog: 7},
          onOpen: (_) {},
        ),
      );

      final Finder critical = find.descendant(
        of: _row(AdminSection.errorLog),
        matching: find.byType(AppBadge),
      );
      expect(tester.widget<AppBadge>(critical).tone, AppBadgeTone.danger);
      expect(tester.getSemantics(critical).label, contains('حرجة'));

      await _pump(
        tester,
        size: const Size(360, 2000),
        body: AdminTabMenu(
          tab: AdminTab.matches,
          owner: true,
          labelOf: (AdminSection section) => section.name,
          counts: const <AdminSection, int>{AdminSection.resultsScoring: 5},
          onOpen: (_) {},
        ),
      );

      final Finder neutral = find.descendant(
        of: _row(AdminSection.resultsScoring),
        matching: find.byType(AppBadge),
      );
      expect(tester.widget<AppBadge>(neutral).tone, AppBadgeTone.primary);
    },
  );
}
