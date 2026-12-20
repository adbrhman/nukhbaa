library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_breakpoints.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session_controller.dart';
import 'admin_nav_counts.dart';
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
import 'screens/sections/club_crests_section.dart';
import 'screens/sections/hidden_accounts_section.dart';
import 'screens/sections/password_reset_section.dart';
import 'screens/sections/h2h_admin_section.dart';
import 'screens/sections/ledger_lookup_section.dart';
import 'screens/sections/new_players_section.dart';
import 'screens/sections/owner_admin_activity_section.dart';
import 'screens/sections/owner_admins_section.dart';
import 'screens/sections/owner_announcements_section.dart';
import 'screens/sections/owner_audit_section.dart';
import 'screens/sections/owner_friend_duels_section.dart';
import 'screens/sections/owner_h2h_section.dart';
import 'screens/sections/owner_switches_section.dart';
import 'screens/sections/person_links_section.dart';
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

/// The menu: one entry per administrative domain, never per action (add,
/// edit, delete and hide are buttons inside "المباريات"). Only sections
/// that exist are listed; a domain with nothing built yet has no entry.
///
/// Ordered by the admin's day (2026-10-07): the home entry alone at the top
/// with no group title, then matches, competitions, players, the system.
/// No group holds a single entry.
const List<({String? title, List<AdminSection> sections})> _adminNavGroups = [
  // script 288: the owners' page, first, for the owner seats alone.
  (title: null, sections: [AdminSection.owner]),
  (title: null, sections: [AdminSection.dashboard]),
  // script 124: fourteen entries. The calls sit with the matches they are
  // for; user names and counted matches are tabs of their partners.
  (
    title: 'المباريات والنتائج',
    sections: [
      AdminSection.fixtures,
      AdminSection.resultsScoring,
      AdminSection.predictions,
    ],
  ),
  (
    title: 'المسابقات والترتيب',
    sections: [
      AdminSection.monthlyCompetitions,
      AdminSection.champions,
      AdminSection.h2hLeague,
    ],
  ),
  (
    title: 'اللاعبون والتواصل',
    sections: [
      AdminSection.users,
      AdminSection.ledger,
      AdminSection.announcements,
      AdminSection.support,
    ],
  ),
  (
    title: 'النظام',
    sections: [
      AdminSection.analytics,
      AdminSection.audit,
      AdminSection.errorLog,
    ],
  ),
];

/// قائمة التنقّل المشتركة بين الشريط الجانبي الدائم (سطح المكتب/اللوحي)
/// والـDrawer المنبثق (الجوال). لا تملك Scaffold أو حالة خاصة بها —
/// [selected]/[onSelect] يُمرَّران من المالك (AdminHubScreen أو AdminShell).
class AdminNavList extends StatelessWidget {
  const AdminNavList({
    super.key,
    required this.selected,
    required this.onSelect,
    this.counts = const <AdminSection, int>{},
    this.owner = false,
  });

  final AdminSection selected;
  final ValueChanged<AdminSection> onSelect;

  /// Whether the signed-in admin holds an owner seat
  /// ([isOwnerAdminSession]): only then is «الإدارة العامة للمالك» listed.
  /// Any other admin's menu has no trace of it (script 288).
  // NK288_07
  final bool owner;

  /// How many things wait in each section ([adminNavCountsProvider]);
  /// an entry with no count shows none.
  final Map<AdminSection, int> counts;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens t = context.tokens;

    return ListView(
      key: const Key('admin.shell.navList'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      children: [
        for (final group in _adminNavGroups)
          if (owner || !group.sections.contains(AdminSection.owner)) ...[
            if (group.title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                // 12px and no tracking: letter spacing pulls joined Arabic
                // letters apart (app_typography.dart, UI-38), and 11px was too
                // small to read (UI-37).
                child: Text(
                  group.title!,
                  style: context.text.labelMedium?.copyWith(
                    color: t.textSecondary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            for (final AdminSection section in group.sections)
              ListTile(
                key: Key('admin.shell.nav.${section.name}'),
                leading: Icon(
                  section.icon,
                  color: section == selected ? t.primary : t.textSecondary,
                ),
                title: Text(
                  adminSectionLabel(section, l10n),
                  style: context.text.bodyMedium?.copyWith(
                    color: section == selected ? t.primaryText : t.textPrimary,
                    fontWeight: section == selected
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
                selected: section == selected,
                selectedTileColor: t.primary.withValues(alpha: 0.08),
                trailing: (counts[section] ?? 0) > 0
                    ? Badge(
                        key: Key('admin.shell.nav.${section.name}.count'),
                        label: Text(
                          counts[section]! > 99 ? '99+' : '${counts[section]}',
                        ),
                      )
                    : null,
                onTap: () => onSelect(section),
              ),
          ],
      ],
    );
  }
}

/// Two related sections under one menu entry (script 124: tabbed): the
/// tabs on top, each section below as it was on its own page.
class AdminTabbedSection extends StatelessWidget {
  const AdminTabbedSection({
    super.key,
    required this.name,
    required this.tabs,
    this.scrollable = false,
    this.columns,
  });

  // NK294_10
  /// Whether the tabs scroll sideways instead of sharing the width: the
  /// owners' page has six (script 294).
  final bool scrollable;

  // NK299_04
  /// Draws the tabs as a grid of this many to a row, every one in sight,
  /// instead of a bar (the owners' page, script 299).
  final int? columns;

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
          if (columns != null)
            _AdminTabGrid(
              name: name,
              labels: <String>[for (final (String, Widget) tab in tabs) tab.$1],
              columns: columns!,
            )
          else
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

/// The tabs of an [AdminTabbedSection] as a grid, [columns] to a row
/// (script 299): a tap selects one, and the selected one is underlined.
class _AdminTabGrid extends StatelessWidget {
  const _AdminTabGrid({
    required this.name,
    required this.labels,
    required this.columns,
  });

  final String name;
  final List<String> labels;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final TabController controller = DefaultTabController.of(context);
    return AnimatedBuilder(
      key: Key('admin.$name.tabs'),
      animation: controller,
      builder: (BuildContext context, Widget? child) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int start = 0; start < labels.length; start += columns)
            // One height for the row, so the underlines line up when one
            // label wraps at large text.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = start; i < start + columns; i++)
                    Expanded(
                      child: i < labels.length
                          ? _cell(context, controller, i)
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, TabController controller, int i) {
    final AppTokens t = context.tokens;
    final bool selected = controller.index == i;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: Key('admin.$name.tab.$i'),
        onTap: () => controller.animateTo(i),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? t.primary : t.border,
                width: selected ? 3 : 1,
              ),
            ),
          ),
          child: Text(
            labels[i],
            textAlign: TextAlign.center,
            style: context.text.titleSmall?.copyWith(
              color: selected ? t.primaryText : t.textSecondary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// جسم لوحة الأدمن حسب القسم المختار. على سطح المكتب/اللوحي يعرض شريطاً
/// جانبياً دائماً بجانب المحتوى؛ على الجوال يعرض المحتوى فقط — التنقّل
/// عبر Drawer يديره [AdminHubScreen] (المالك الوحيد لحالة `selected`).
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
      AdminSection.errorLog => const ErrorLogSection(),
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
    final AppTokens t = context.tokens;
    final bool isMobile = AppBreakpoints.isMobile(context);

    final Widget body = Padding(
      key: const Key('admin.shell.body'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: _bodyFor(selected),
    );

    if (isMobile) return body;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          key: const Key('admin.shell.sidebar'),
          width: 240,
          child: Material(
            color: t.surface,
            child: Consumer(
              builder: (context, ref, _) => AdminNavList(
                selected: selected,
                onSelect: onSelect,
                counts: ref.watch(adminNavCountsProvider),
                owner: isOwnerAdminSession(
                  ref.watch(sessionControllerProvider).value,
                ),
              ),
            ),
          ),
        ),
        VerticalDivider(width: 1, color: t.border),
        Expanded(child: body),
      ],
    );
  }
}

/// «الإدارة العامة للمالك» (script 288, decision Q01): the owner seats'
/// own page, the first section they see. It holds the owner's tools,
/// moved here from the competitions and players sections: the club crests,
/// the hidden accounts and the linked people. More of the owner's report
/// joins it batch by batch. For anyone else it draws nothing, and the
/// server answers its routes as paths with no route.
class OwnerGeneralSection extends ConsumerWidget {
  /// Creates the section.
  const OwnerGeneralSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isOwnerAdminSession(ref.watch(sessionControllerProvider).value)) {
      return const SizedBox.shrink(key: Key('admin.owner.none'));
    }
    return const AdminTabbedSection(
      name: 'owner',
      // script 299: four to a row, every tab in sight.
      columns: 4,
      tabs: <(String, Widget)>[
        // script 289: the owners' switches, first: the emergency stops.
        ('المفاتيح', OwnerSwitchesSection()),
        // script 290: the admins' announcements held for review.
        ('الإعلانات', OwnerAnnouncementsSection()),
        // script 294: the admins, their roles and sessions.
        ('المشرفون', OwnerAdminsSection()),
        // script 300: what the admins changed, for the owners to check.
        ('سجل المشرفين', OwnerAdminActivitySection()),
        // script 347: what an owner seat did, for the owners alone.
        ('سجلي', OwnerAuditSection()),
        ('الشعارات', ClubCrestsSection()),
        ('المخفيون', HiddenAccountsSection()),
        // script 439: a temporary password for an account that lost its own.
        ('كلمة المرور', PasswordResetSection()),
        ('الأشخاص', PersonLinksSection()),
        // script 304: the head-to-head league in the owners' hands.
        ('المواجهات', OwnerH2hSection()),
        // NKfdl28a: the friend duel rooms.
        ('الغرف', OwnerFriendDuelsSection()),
      ],
    );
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
