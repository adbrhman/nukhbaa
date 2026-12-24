library;

// NKadm02bb
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session_controller.dart';
import 'admin_providers.dart';
import 'admin_sections.dart';
import 'screens/sections/admin_analytics_section.dart';
import 'screens/sections/admin_home_section.dart';
import 'screens/sections/admin_predictions_section.dart';
import 'screens/sections/announcement_section.dart';
import 'screens/sections/admin_counted_fixtures_section.dart';
import 'screens/sections/audit_log_section.dart';
import 'screens/sections/champion_admin_section.dart';
import 'screens/sections/cup_champions_admin_section.dart';
import 'screens/sections/error_log_section.dart';
import 'screens/sections/admin_monthly_competitions_section.dart';
import 'screens/sections/admin_support_section.dart';
import 'screens/sections/fixtures_admin_section.dart';
import 'screens/sections/hidden_accounts_section.dart';
import 'screens/sections/h2h_admin_section.dart';
import 'screens/sections/ledger_lookup_section.dart';
import 'screens/sections/new_players_section.dart';
import 'screens/sections/owner_center_section.dart';
import 'screens/sections/results_scoring_section.dart';
import 'screens/sections/shared_devices_section.dart';
import 'screens/sections/user_names_section.dart';
import 'screens/sections/user_sanction_section.dart';
import 'screens/sections/week_champion_admin_section.dart';

String adminSectionLabel(AdminSection section, AppLocalizations l10n) {
  return switch (section) {
    AdminSection.owner => 'الإدارة العامة للمالك',
    AdminSection.dashboard => l10n.adminDashboardTab,
    AdminSection.monthlyCompetitions => l10n.adminMonthlyCompetitionsTab,
    AdminSection.fixtures => 'المباريات',
    AdminSection.predictions => l10n.adminPredictionsTab,
    AdminSection.resultsScoring => l10n.adminResultsScoringTab,
    AdminSection.users => l10n.adminUsersTab,
    AdminSection.announcements => 'إرسال إشعار',
    AdminSection.support => 'رسائل الدعم',
    AdminSection.ledger => 'سجل النقاط',
    AdminSection.analytics => 'التحليلات',
    AdminSection.audit => l10n.adminAuditLogTab,
    AdminSection.errorLog => 'سجل الأخطاء',
    AdminSection.champions => 'الترتيب والأبطال',
    AdminSection.h2hLeague => 'دوري المواجهات',
  };
}

/// Two related sections under one entry (script 124: tabbed): the
/// tabs on top, each section below as it was on its own page.
class AdminTabbedSection extends StatelessWidget {
  const AdminTabbedSection({
    super.key,
    required this.name,
    required this.tabs,
    this.scrollable = false,
  });

  // NK294_10
  // NKadm03a_06
  /// Whether the tabs scroll sideways instead of sharing the width.
  final bool scrollable;

  /// Keys the tab bar (`admin.<name>.tabs`) and each tab.
  final String name;

  /// Each tab's label and its section.
  final List<(String, Widget)> tabs;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // NKadm03a_07
          TabBar(
            key: Key('admin.$name.tabs'),
            isScrollable: scrollable,
            tabAlignment: scrollable ? TabAlignment.start : null,
            labelColor: t.primaryText,
            unselectedLabelColor: t.textSecondary,
            indicatorColor: t.primary,
            dividerColor: t.border,
            tabs: <Widget>[
              for (int i = 0; i < tabs.length; i++)
                Tab(key: Key('admin.$name.tab.$i'), text: tabs[i].$1),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                for (final (String, Widget) tab in tabs) tab.$2,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// NK421_03
/// «الترتيب والأبطال» (script 241): the month's champion, the Elite Cup's and -- for an
/// owner seat alone (script 421) -- the week's. The weeks' routes are the
/// owner's (`/owner/weeks`), so any other admin sees two tabs and the app
/// sends nothing for the third.
class AdminChampionsSection extends ConsumerWidget {
  /// Creates the section.
  const AdminChampionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool owner = isOwnerAdminSession(
      ref.watch(sessionControllerProvider).value,
    );
    return AdminTabbedSection(
      name: 'champions',
      tabs: <(String, Widget)>[
        ('بطل الشهر', const ChampionAdminSection()),
        ('كأس النخبة', const CupChampionsAdminSection()),
        if (owner) ('بطل الأسبوع', const WeekChampionAdminSection()),
      ],
    );
  }
}

/// جسم قسم واحد من لوحة الأدمن. التبويبات حوله يديرها [AdminHubScreen]
/// (المالك الوحيد لحالة القسم المختار).
class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.selected, required this.onSelect});

  final AdminSection selected;
  final ValueChanged<AdminSection> onSelect;

  Widget _bodyFor(AdminSection section) {
    return switch (section) {
      // script 288: the owners' page; its body is empty for anyone else.
      AdminSection.owner => const OwnerGeneralSection(),
      AdminSection.dashboard => AdminHomeSection(onNavigate: onSelect),
      // script 288: the club crests moved to the owners' page.
      AdminSection.monthlyCompetitions =>
        const AdminMonthlyCompetitionsSection(),
      AdminSection.audit => const AuditLogSection(),
      // NKadm04a_08: the list the tab's red count speaks of, when there is one.
      AdminSection.errorLog => Consumer(
        builder: (context, ref, _) {
          final int critical =
              ref.watch(adminAttentionProvider).value?.criticalErrors ?? 0;
          return ErrorLogSection(
            initialList: critical > 0 ? 'critical' : 'new',
          );
        },
      ),
      AdminSection.analytics => const AdminAnalyticsSection(),
      // script 124: tabs -- the accounts, then their names; script 259:
      // the owner admin's hidden accounts, for him alone.
      AdminSection.users => const AdminUsersSection(),
      AdminSection.announcements => const AnnouncementSection(),
      AdminSection.support => const AdminSupportSection(),
      AdminSection.ledger => const LedgerLookupSection(),
      AdminSection.fixtures => const FixturesAdminSection(),
      // script 124: tabs -- recording results, then the counted matches.
      AdminSection.resultsScoring => const AdminTabbedSection(
        name: 'results',
        tabs: <(String, Widget)>[
          ('تسجيل النتائج', ResultsScoringSection()),
          ('المحتسبة', AdminCountedFixturesSection()),
        ],
      ),
      AdminSection.predictions => const AdminPredictionsSection(),
      // script 241: tabs -- the month's champion, then the Elite Cup's;
      // script 421 adds the week's for an owner seat.
      AdminSection.champions => const AdminChampionsSection(),
      AdminSection.h2hLeague => const H2hAdminSection(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('admin.shell.body'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: _bodyFor(selected),
    );
  }
}

/// «الإدارة العامة للمالك» (script 288, decision Q01): the owner seats'
/// own page, under their «المالك» tab (NKadm02c). It draws the owners' center
/// ([OwnerCenterSection], adm03a). For anyone else it draws nothing, and the
/// server answers its routes as paths with no route.
class OwnerGeneralSection extends ConsumerWidget {
  /// Creates the section.
  const OwnerGeneralSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isOwnerAdminSession(ref.watch(sessionControllerProvider).value)) {
      return const SizedBox.shrink(key: Key('admin.owner.none'));
    }
    // NKadm03a_08
    return const OwnerCenterSection();
  }
}

/// The users section's tabs: the accounts, their names, the shared phones
/// and the new players. The owner's hidden accounts and linked people moved
/// to «الإدارة العامة للمالك» (script 288).
class AdminUsersSection extends StatelessWidget {
  /// Creates the section.
  const AdminUsersSection({super.key});

  @override
  Widget build(BuildContext context) {
    return const AdminTabbedSection(
      name: 'users',
      tabs: <(String, Widget)>[
        ('الحسابات', UserSanctionSection()),
        ('الأسماء', UserNamesSection()),
        // script 200: the phones played with several accounts.
        ('الأجهزة', SharedDevicesSection()),
        // script 202: who joined this week, and a message to each.
        ('الجدد', NewPlayersSection()),
      ],
    );
  }
}
