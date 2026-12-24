library;

// NKadm07b_01
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_breakpoints.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../auth/session_controller.dart';
import '../auth/session_state.dart';
import 'admin_nav_counts.dart';
import 'admin_sections.dart';
import 'admin_shell.dart';
import 'admin_tabs.dart';
import 'screens/admin_matches_page.dart';
import 'screens/admin_players_page.dart';
// NKadm07b_02
import 'screens/admin_search_page.dart';
import 'screens/sections/hidden_accounts_section.dart';
// NKadm07a_01
import 'widgets/admin_home_title.dart';
import 'widgets/admin_tab_nav.dart';

/// نقطة الدخول العليا للوحة الأدمن: أربعة تبويبات ([AdminBottomBar] على
/// الجوال و[AdminSideRail] على الشاشات العريضة) بدل القائمة الجانبية
/// (adm02bb). الرئيسية تفتح قسمها مباشرة، وغيرها تعرض قائمة أقسامها
/// ([AdminTabMenu])، والقسم المختار يرسمه [AdminShell].
class AdminHubScreen extends ConsumerStatefulWidget {
  const AdminHubScreen({super.key, this.initialSection, this.now});

  // NKadm07a_02
  /// The clock of the home page's head; null reads the real time.
  final DateTime Function()? now;

  /// The section opened first; the home page when null, whatever the role
  /// (adm02c). A push about the support inbox opens «رسائل الدعم» (script
  /// 167).
  final AdminSection? initialSection;

  @override
  ConsumerState<AdminHubScreen> createState() => _AdminHubScreenState();
}

class _AdminHubScreenState extends ConsumerState<AdminHubScreen> {
  // NKadm02bb
  /// The section on screen; null while [_menuTab]'s list of sections is.
  AdminSection? _section = AdminSection.dashboard;

  /// The tab whose list shows while [_section] is null.
  AdminTab _menuTab = AdminTab.home;

  // NKadm05ab_01
  /// The matches page's segment, kept while the panel is open.
  AdminMatchesSegment _segment = AdminMatchesSegment.fixtures;

  // NKadm07b_03
  /// The name the search asked the players page to look for, taken once.
  String? _playerQuery;

  /// The search page; what was picked there opens once it has closed.
  Future<void> _openSearch({required bool owner}) async {
    final AdminSearchPick? pick = await Navigator.of(context)
        .push<AdminSearchPick>(
          MaterialPageRoute<AdminSearchPick>(
            builder: (_) => AdminSearchPage(owner: owner),
          ),
        );
    if (pick == null || !mounted) return;
    _playerQuery = pick.player;
    // The next frame builds the players page with it; later ones have none.
    WidgetsBinding.instance.addPostFrameCallback((_) => _playerQuery = null);
    setState(() => _place(pick.section));
  }

  @override
  void initState() {
    super.initState();
    final AdminSection? first = widget.initialSection;
    if (first != null) _place(first);
  }

  /// Puts [section] on screen: «المباريات» and «النتائج» are segments of the
  /// matches page, every other section is a page of its own.
  void _place(AdminSection section) {
    // NKadm06a_01
    // Finding a player is the players page itself.
    if (section == AdminSection.users) {
      _section = null;
      _menuTab = AdminTab.players;
      return;
    }
    final AdminMatchesSegment? segment = adminMatchesSegmentOf(section);
    if (segment != null) _segment = segment;
    if (segment == AdminMatchesSegment.fixtures ||
        segment == AdminMatchesSegment.results) {
      _section = null;
      _menuTab = AdminTab.matches;
    } else {
      _section = section;
    }
  }

  void _open(AdminSection section) {
    if (section == _section) return;
    setState(() => _place(section));
  }

  /// The home tab holds one section and opens it; any other tab opens its
  /// list, which is also the way back to the list from one of its sections.
  void _openTab(AdminTab tab) {
    if (tab == AdminTab.home) {
      _open(AdminSection.dashboard);
      return;
    }
    if (_section == null && _menuTab == tab) return;
    setState(() {
      _section = null;
      _menuTab = tab;
    });
  }

  // NKadm02c
  /// One step back from [page]: a section goes to its tab's list; a list, or
  /// the home tab, goes to the home page.
  void _back(AdminSection? page, AdminTab tab) {
    if (page != null && tab != AdminTab.home) {
      setState(() {
        _section = null;
        _menuTab = tab;
      });
      return;
    }
    _open(AdminSection.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens t = context.tokens;
    final bool isMobile = AppBreakpoints.isMobile(context);
    final SessionState? session = ref.watch(sessionControllerProvider).value;
    final bool owner = isOwnerAdminSession(session);
    // NK306B_01
    // A signed-in admin whose owner seat is gone, withdrawn while this page
    // shows, sees the home page and its title, not the owners' title over an
    // empty body. Until the session is read the section is kept, so a seat
    // is not sent away while /me is still on its way.
    final bool signedIn = session is SessionAuthenticated;
    AdminSection? shown = _section;
    if (signedIn && !owner && shown == AdminSection.owner) {
      shown = AdminSection.dashboard;
    }
    // The same for a tab's list the role no longer has.
    if (signedIn &&
        shown == null &&
        !adminTabs(owner: owner).contains(_menuTab)) {
      shown = AdminSection.dashboard;
    }
    final AdminSection? page = shown;
    final AdminTab tab = page == null
        ? _menuTab
        : adminTabOf(page, owner: owner);

    // Each tab keeps its own scroll: its list, and the home page. The
    // route's PageStorage holds the offsets under these keys.
    final Widget content;
    // NKadm05ab_02
    if (page == null && _menuTab == AdminTab.matches) {
      content = AdminMatchesPage(
        segment: _segment,
        onSelect: (AdminMatchesSegment segment) =>
            setState(() => _segment = segment),
        onOpen: _open,
      );
    } else if (page == null && _menuTab == AdminTab.players) {
      // NKadm06a_02
      content = KeyedSubtree(
        key: const PageStorageKey<String>('admin.scroll.players'),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Consumer(
            builder: (context, ref, _) => AdminPlayersPage(
              counts: ref.watch(adminNavCountsProvider),
              onOpen: _open,
              // NKadm07b_04
              initialQuery: _playerQuery,
            ),
          ),
        ),
      );
    } else if (page == null) {
      content = KeyedSubtree(
        key: PageStorageKey<String>('admin.scroll.${tab.name}'),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Consumer(
            builder: (context, ref, _) => AdminTabMenu(
              tab: tab,
              owner: owner,
              counts: ref.watch(adminNavCountsProvider),
              labelOf: (AdminSection section) =>
                  adminSectionLabel(section, l10n),
              onOpen: _open,
            ),
          ),
        ),
      );
    } else if (page == AdminSection.dashboard) {
      content = KeyedSubtree(
        key: const PageStorageKey<String>('admin.scroll.home'),
        child: AdminShell(selected: page, onSelect: _open),
      );
    } else {
      content = AdminShell(selected: page, onSelect: _open);
    }

    // Back goes one step at a time: a section, its tab's list, the home
    // page, then out of the panel.
    return PopScope<Object?>(
      canPop: page == AdminSection.dashboard,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _back(page, tab);
      },
      child: Scaffold(
        key: const Key('admin.hub.scaffold'),
        backgroundColor: t.background,
        appBar: AppBar(
          // NKadm07a_03
          title: page == AdminSection.dashboard
              ? AdminHomeTitle(now: (widget.now ?? DateTime.now)())
              : Text(page == null ? tab.label : adminSectionLabel(page, l10n)),
          // NKadm07b_05
          actions: <Widget>[
            if (page == AdminSection.dashboard)
              IconButton(
                key: const Key('admin.hub.search'),
                tooltip: 'بحث',
                icon: const Icon(Icons.search_rounded),
                onPressed: () => unawaited(_openSearch(owner: owner)),
              ),
          ],
        ),
        bottomNavigationBar: isMobile
            ? Consumer(
                builder: (context, ref, _) => AdminBottomBar(
                  selected: tab,
                  owner: owner,
                  counts: ref.watch(adminNavCountsProvider),
                  onSelect: _openTab,
                ),
              )
            : null,
        body: SafeArea(
          child: isMobile
              ? content
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Consumer(
                      builder: (context, ref, _) => AdminSideRail(
                        selected: tab,
                        owner: owner,
                        counts: ref.watch(adminNavCountsProvider),
                        onSelect: _openTab,
                      ),
                    ),
                    VerticalDivider(width: 1, color: t.border),
                    Expanded(child: content),
                  ],
                ),
        ),
      ),
    );
  }
}
