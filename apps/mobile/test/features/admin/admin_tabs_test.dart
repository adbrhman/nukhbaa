/// Which admin sections sit under which tab, by role (adm02a): a section left
/// out of every tab could never be opened once the bar replaces the menu.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/admin/admin_sections.dart';
import 'package:mobile/features/admin/admin_tabs.dart';

List<AdminSection> _all({required bool owner}) => <AdminSection>[
  for (final AdminTab tab in adminTabs(owner: owner))
    ...adminTabSections(tab, owner: owner),
];

void main() {
  test('four tabs; the last one follows the role', () {
    expect(adminTabs(owner: true), <AdminTab>[
      AdminTab.home,
      AdminTab.matches,
      AdminTab.players,
      AdminTab.owner,
    ]);
    expect(adminTabs(owner: false), <AdminTab>[
      AdminTab.home,
      AdminTab.matches,
      AdminTab.players,
      AdminTab.system,
    ]);
  });

  test('an owner reaches every section exactly once', () {
    final List<AdminSection> all = _all(owner: true);
    expect(all, hasLength(AdminSection.values.length));
    expect(all.toSet(), AdminSection.values.toSet());
  });

  test('another admin gets neither the owner page nor the error log', () {
    final List<AdminSection> all = _all(owner: false);
    expect(all, hasLength(AdminSection.values.length - 2));
    expect(
      all.toSet(),
      AdminSection.values.toSet()
        ..remove(AdminSection.owner)
        ..remove(AdminSection.errorLog),
    );
    expect(adminTabSections(AdminTab.owner, owner: false), isEmpty);
  });

  test('a section names its tab; a hidden one falls back to home', () {
    expect(adminTabOf(AdminSection.support, owner: false), AdminTab.players);
    expect(adminTabOf(AdminSection.audit, owner: true), AdminTab.owner);
    expect(adminTabOf(AdminSection.audit, owner: false), AdminTab.system);
    expect(adminTabOf(AdminSection.errorLog, owner: false), AdminTab.home);
  });
}
