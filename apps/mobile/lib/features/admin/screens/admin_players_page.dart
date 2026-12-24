/// The players tab's page (adm06a): the player search, then one row for the
/// support inbox, the announcement, the names, the shared phones, the new
/// players and the points log. A found player opens his own page.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/ui/app_badge.dart';
import '../../../l10n/app_localizations.dart';
import '../admin_sections.dart';
import '../admin_shell.dart';
import '../widgets/admin_ui_kit.dart';
import 'sections/new_players_section.dart';
import 'sections/shared_devices_section.dart';
import 'sections/user_names_section.dart';
import 'sections/user_sanction_section.dart';

class AdminPlayersPage extends StatelessWidget {
  const AdminPlayersPage({
    super.key,
    required this.onOpen,
    this.counts = const <AdminSection, int>{},
    this.initialQuery,
  });

  // NKadm07b_06
  /// A name the panel's search asked to look for.
  final String? initialQuery;

  /// Opens the support inbox, the announcement or the points log.
  final ValueChanged<AdminSection> onOpen;

  /// What waits in each section, as the tab's badge counts it.
  final Map<AdminSection, int> counts;

  /// A page of its own over the panel; back returns here.
  Future<void> _push(
    BuildContext context, {
    required String name,
    required String title,
    required Widget body,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => Scaffold(
        key: Key('admin.players.$name'),
        backgroundColor: context.tokens.background,
        appBar: AppBar(title: Text(title)),
        body: SafeArea(child: body),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int unread = counts[AdminSection.support] ?? 0;

    Widget section(AdminSection of, String status, {Widget? trailing}) =>
        AdminSectionRow(
          key: Key('admin.tabMenu.section.${of.name}'),
          title: adminSectionLabel(of, l10n),
          icon: of.icon,
          status: status,
          trailing: trailing,
          onTap: () => onOpen(of),
        );

    Widget page(
      String name,
      String title,
      IconData icon,
      String status,
      Widget body,
    ) => AdminSectionRow(
      key: Key('admin.players.row.$name'),
      title: title,
      icon: icon,
      status: status,
      onTap: () => _push(
        context,
        name: 'page.$name',
        title: title,
        body: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: body,
        ),
      ),
    );

    // Not a lazy list: the search and what it found stay while the rows
    // below them are read.
    return SingleChildScrollView(
      key: const Key('admin.tabMenu.players'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Its own storage key: the field's scroll is not the page's.
          KeyedSubtree(
            key: const PageStorageKey<String>('admin.players.search'),
            child: UserSearchCard(
              // NKadm07b_07
              initialQuery: initialQuery,
              onSelected: (UserSummaryDto user) => _push(
                context,
                name: 'profile',
                title: 'ملف اللاعب',
                body: UserSanctionSection(user: user),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          section(
            AdminSection.support,
            // A count not read yet is not said as zero.
            unread > 0 ? 'غير المقروءة: $unread' : 'محادثات اللاعبين',
            trailing: unread > 0
                ? AppBadge(
                    label: unread > 99 ? '99+' : '$unread',
                    tone: AppBadgeTone.primary,
                  )
                : null,
          ),
          section(AdminSection.announcements, 'رسالة إلى كل اللاعبين'),
          page(
            'names',
            'الأسماء المكررة',
            Icons.badge_rounded,
            'المكررة وتعديل اسم لاعب',
            const UserNamesSection(),
          ),
          page(
            'devices',
            'الأجهزة المشتركة',
            Icons.devices_rounded,
            'حسابات لعبت من جهاز واحد',
            const SharedDevicesSection(),
          ),
          page(
            'new',
            'اللاعبون الجدد',
            Icons.person_add_alt_rounded,
            'المنضمون حديثاً ومراسلتهم',
            const NewPlayersSection(),
          ),
          section(AdminSection.ledger, 'حركة نقاط لاعب في شهر'),
        ],
      ),
    );
  }
}
