/// The matches tab's page (NKadm05ab): «المباريات», «النتائج» and «المسابقات»
/// under one segmented control, in place of the tab's list of six rows.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/ui/segmented_pills.dart';
import '../../../l10n/app_localizations.dart';
import '../admin_nav_counts.dart';
import '../admin_sections.dart';
import '../admin_shell.dart';
import '../admin_tabs.dart';
import '../widgets/admin_tab_nav.dart';

/// The page's segments, in reading order.
enum AdminMatchesSegment {
  fixtures('المباريات'),
  results('النتائج'),
  competitions('المسابقات');

  const AdminMatchesSegment(this.label);

  final String label;
}

/// The rows of «المسابقات». The predictions stay here until the match's own
/// sheet opens them (adm05b).
const List<AdminSection> adminCompetitionSections = <AdminSection>[
  AdminSection.monthlyCompetitions,
  AdminSection.champions,
  AdminSection.h2hLeague,
  AdminSection.predictions,
];

/// The segment showing [section]; null when the matches page does not.
AdminMatchesSegment? adminMatchesSegmentOf(AdminSection section) {
  if (section == AdminSection.fixtures) return AdminMatchesSegment.fixtures;
  if (section == AdminSection.resultsScoring) {
    return AdminMatchesSegment.results;
  }
  return adminCompetitionSections.contains(section)
      ? AdminMatchesSegment.competitions
      : null;
}

class AdminMatchesPage extends ConsumerWidget {
  const AdminMatchesPage({
    super.key,
    required this.segment,
    required this.onSelect,
    required this.onOpen,
  });

  final AdminMatchesSegment segment;
  final ValueChanged<AdminMatchesSegment> onSelect;

  /// Opens one of the competitions rows.
  final ValueChanged<AdminSection> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Map<AdminSection, int> counts = ref.watch(adminNavCountsProvider);

    // What waits in a segment is said beside its name.
    String labelOf(AdminMatchesSegment of) {
      int waiting = 0;
      for (final MapEntry<AdminSection, int> entry in counts.entries) {
        if (adminMatchesSegmentOf(entry.key) == of) waiting += entry.value;
      }
      if (waiting == 0) return of.label;
      return '${of.label} ${waiting > 99 ? '99+' : '$waiting'}';
    }

    final Widget body = switch (segment) {
      AdminMatchesSegment.fixtures => AdminShell(
        selected: AdminSection.fixtures,
        onSelect: onOpen,
      ),
      AdminMatchesSegment.results => AdminShell(
        selected: AdminSection.resultsScoring,
        onSelect: onOpen,
      ),
      // Only this list keeps its scroll: under a PageStorage key the results
      // tabs would restore a page their tab bar does not show.
      AdminMatchesSegment.competitions => KeyedSubtree(
        key: const PageStorageKey<String>('admin.scroll.matches'),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: AdminTabMenu(
            tab: AdminTab.matches,
            owner: false,
            sections: adminCompetitionSections,
            counts: counts,
            labelOf: (AdminSection section) => adminSectionLabel(section, l10n),
            onOpen: onOpen,
          ),
        ),
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            0,
          ),
          // Three names share a phone's width: past this they are cut.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: SegmentedPills(
              keyPrefix: 'admin.matches.segment',
              labels: <String>[
                for (final AdminMatchesSegment of in AdminMatchesSegment.values)
                  labelOf(of),
              ],
              selectedIndex: segment.index,
              onSelected: (int index) =>
                  onSelect(AdminMatchesSegment.values[index]),
            ),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}
