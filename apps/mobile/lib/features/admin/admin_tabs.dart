/// The panel's tabs and which sections each holds, by role (admin redesign,
/// adm02a). `widgets/admin_tab_nav.dart` draws them.
library;

// NKadm02bb
import 'package:flutter/material.dart';

import 'admin_sections.dart';

enum AdminTab {
  home(label: 'الرئيسية', icon: Icons.dashboard_rounded),
  matches(label: 'المباريات', icon: Icons.sports_soccer_rounded),
  players(label: 'اللاعبون والدعم', icon: Icons.people_alt_rounded),
  owner(label: 'المالك', icon: Icons.admin_panel_settings_rounded),
  system(label: 'النظام', icon: Icons.insights_rounded);

  const AdminTab({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// The bar's tabs in order: an owner seat gets «المالك», any other admin
/// «النظام» in its place.
List<AdminTab> adminTabs({required bool owner}) => <AdminTab>[
  AdminTab.home,
  AdminTab.matches,
  AdminTab.players,
  if (owner) AdminTab.owner else AdminTab.system,
];

/// The sections under [tab], in order; empty for a tab the role does not have.
/// The error log is for owner seats only (the server refuses anyone else).
List<AdminSection> adminTabSections(AdminTab tab, {required bool owner}) {
  if (!adminTabs(owner: owner).contains(tab)) return const <AdminSection>[];
  return switch (tab) {
    AdminTab.home => const <AdminSection>[AdminSection.dashboard],
    AdminTab.matches => const <AdminSection>[
      AdminSection.fixtures,
      AdminSection.resultsScoring,
      AdminSection.predictions,
      AdminSection.monthlyCompetitions,
      AdminSection.champions,
      AdminSection.h2hLeague,
    ],
    AdminTab.players => const <AdminSection>[
      AdminSection.users,
      AdminSection.ledger,
      AdminSection.announcements,
      AdminSection.support,
    ],
    AdminTab.owner => const <AdminSection>[
      AdminSection.owner,
      AdminSection.errorLog,
      AdminSection.analytics,
      AdminSection.audit,
    ],
    AdminTab.system => const <AdminSection>[
      AdminSection.analytics,
      AdminSection.audit,
    ],
  };
}

/// The tab holding [section]; the home tab when the role does not have it.
AdminTab adminTabOf(AdminSection section, {required bool owner}) =>
    adminTabs(owner: owner).firstWhere(
      (AdminTab tab) => adminTabSections(tab, owner: owner).contains(section),
      orElse: () => AdminTab.home,
    );
