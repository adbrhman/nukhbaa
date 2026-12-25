/// The panel's navigation parts (NKadm02ba): the phone's bottom bar, the
/// wide screen's side rail, and the list of one tab's sections. The hub
/// draws them in place of the old menu (adm02bb).
library;

// NKadm02bb
import 'package:flutter/material.dart';

import '../../../core/design/app_sizes.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/ui/app_badge.dart';
import '../admin_sections.dart';
import '../admin_tabs.dart';
import 'admin_ui_kit.dart';

/// The rail's width: wider than the four words it holds, so none is cut.
const double adminSideRailWidth = 112;

/// The labels grow with the system text up to this, as Material's own
/// navigation bar does: four tabs share 360px, and past it a word breaks.
const double _maxLabelScale = 1.3;

/// What waits under each tab: the sum of its sections' counts. A section
/// the role does not have adds nothing.
Map<AdminTab, int> adminTabCounts(
  Map<AdminSection, int> counts, {
  required bool owner,
}) => <AdminTab, int>{
  for (final AdminTab tab in adminTabs(owner: owner))
    tab: adminTabSections(tab, owner: owner).fold<int>(
      0,
      (int sum, AdminSection section) => sum + (counts[section] ?? 0),
    ),
};

String _countText(int count) => count > 99 ? '99+' : '$count';

// NKadm09a_01
/// The sections whose count is drawn red: the critical errors alone. Every
/// other count stays neutral, so red keeps its one meaning.
const Set<AdminSection> adminCriticalSections = <AdminSection>{
  AdminSection.errorLog,
};

/// What is critical under each tab: the sum of its critical sections'
/// counts, the part of [adminTabCounts] that is drawn red.
Map<AdminTab, int> adminTabCriticalCounts(
  Map<AdminSection, int> counts, {
  required bool owner,
}) => <AdminTab, int>{
  for (final AdminTab tab in adminTabs(owner: owner))
    tab: adminTabSections(tab, owner: owner)
        .where(adminCriticalSections.contains)
        .fold<int>(
          0,
          (int sum, AdminSection section) => sum + (counts[section] ?? 0),
        ),
};

/// A tab's spoken name: what waits and how much of it is critical, so the
/// red is never the only sign.
String _tabSpoken(String name, int count, int critical) {
  if (count == 0) {
    return 'تبويب $name';
  }
  if (critical == count) {
    return 'تبويب $name، $count بانتظارك، أخطاء حرجة';
  }
  if (critical > 0) {
    return 'تبويب $name، $count بانتظارك، منها $critical حرجة';
  }
  return 'تبويب $name، $count بانتظارك';
}

/// The four tabs along the bottom of a phone.
class AdminBottomBar extends StatelessWidget {
  const AdminBottomBar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.owner,
    this.counts = const <AdminSection, int>{},
  });

  final AdminTab selected;
  final ValueChanged<AdminTab> onSelect;
  final bool owner;
  final Map<AdminSection, int> counts;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final Map<AdminTab, int> waiting = adminTabCounts(counts, owner: owner);
    // NKadm09a_02
    final Map<AdminTab, int> critical = adminTabCriticalCounts(
      counts,
      owner: owner,
    );
    return Material(
      color: t.surface,
      shape: Border(top: BorderSide(color: t.border)),
      child: SafeArea(
        top: false,
        // One height for the four: the tallest label decides it.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final AdminTab tab in adminTabs(owner: owner))
                Expanded(
                  child: _AdminTabCell(
                    tab: tab,
                    selected: tab == selected,
                    count: waiting[tab] ?? 0,
                    // NKadm09a_04
                    critical: critical[tab] ?? 0,
                    onTap: () => onSelect(tab),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The same tabs down the side of a tablet or a desktop.
class AdminSideRail extends StatelessWidget {
  const AdminSideRail({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.owner,
    this.counts = const <AdminSection, int>{},
  });

  final AdminTab selected;
  final ValueChanged<AdminTab> onSelect;
  final bool owner;
  final Map<AdminSection, int> counts;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final Map<AdminTab, int> waiting = adminTabCounts(counts, owner: owner);
    // NKadm09a_03
    final Map<AdminTab, int> critical = adminTabCriticalCounts(
      counts,
      owner: owner,
    );
    return SizedBox(
      width: adminSideRailWidth,
      child: Material(
        color: t.surface,
        // Scrolls on a short window at large text.
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final AdminTab tab in adminTabs(owner: owner))
                _AdminTabCell(
                  tab: tab,
                  selected: tab == selected,
                  count: waiting[tab] ?? 0,
                  // NKadm09a_05
                  critical: critical[tab] ?? 0,
                  onTap: () => onSelect(tab),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One tab: its icon, its count and its name. The current one is filled
/// behind the icon and bold, so it is not told by colour alone.
class _AdminTabCell extends StatelessWidget {
  const _AdminTabCell({
    required this.tab,
    required this.selected,
    required this.count,
    // NKadm09a_06
    required this.critical,
    required this.onTap,
  });

  final AdminTab tab;
  final bool selected;
  final int count;

  /// How many of [count] are critical errors; all of it draws the count red.
  final int critical;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final Color color = selected ? t.primaryText : t.textSecondary;
    // NKadm09a_07
    // Red only when all that waits is critical errors: a mixed count stays
    // neutral and is told in words.
    final bool red = count > 0 && critical == count;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      // NKadm09a_08
      label: _tabSpoken(tab.label, count, critical),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        key: Key('admin.tabs.${tab.name}'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.sm,
            ),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: _maxLabelScale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? t.primary.withValues(alpha: 0.2) : null,
                      borderRadius: BorderRadius.circular(AppSizes.pillRadius),
                    ),
                    child: Badge(
                      key: count > 0
                          ? Key('admin.tabs.${tab.name}.count')
                          : null,
                      isLabelVisible: count > 0,
                      // NKadm09a_09
                      // Red is kept for critical errors; the rest is neutral.
                      backgroundColor: red ? t.errorFill : t.primaryText,
                      textColor: red ? context.scheme.onError : t.background,
                      label: Text(_countText(count)),
                      child: Icon(
                        tab.icon,
                        color: color,
                        size: AppSizes.iconMd,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    tab.label,
                    textAlign: TextAlign.center,
                    style: context.text.labelMedium?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The sections under [tab], one row each, with what waits in each.
class AdminTabMenu extends StatelessWidget {
  const AdminTabMenu({
    super.key,
    required this.tab,
    required this.owner,
    required this.labelOf,
    required this.onOpen,
    this.counts = const <AdminSection, int>{},
    this.sections,
  });

  final AdminTab tab;
  final bool owner;

  // NKadm05ab_03
  /// The rows to list; all of the tab's sections when null.
  final List<AdminSection>? sections;

  /// The section's name, as the page's title says it.
  final String Function(AdminSection section) labelOf;
  final ValueChanged<AdminSection> onOpen;
  final Map<AdminSection, int> counts;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: Key('admin.tabMenu.${tab.name}'),
      children: <Widget>[
        for (final AdminSection section
            in sections ?? adminTabSections(tab, owner: owner))
          AdminSectionRow(
            key: Key('admin.tabMenu.section.${section.name}'),
            title: labelOf(section),
            icon: section.icon,
            trailing: (counts[section] ?? 0) > 0
                // NKadm09a_10
                ? _SectionCount(
                    count: counts[section]!,
                    critical: adminCriticalSections.contains(section),
                  )
                : null,
            onTap: () => onOpen(section),
          ),
      ],
    );
  }
}

// NKadm09a_11
/// A section's count beside its row: the number on a neutral badge, or on a
/// red one, said aloud as critical, when the section is the critical errors.
class _SectionCount extends StatelessWidget {
  const _SectionCount({required this.count, required this.critical});

  final int count;
  final bool critical;

  @override
  Widget build(BuildContext context) {
    final AppBadge badge = AppBadge(
      label: _countText(count),
      tone: critical ? AppBadgeTone.danger : AppBadgeTone.primary,
    );
    if (!critical) return badge;
    return Semantics(
      label: '${_countText(count)} حرجة',
      excludeSemantics: true,
      child: badge,
    );
  }
}
