/// The panel's search (adm07b), opened from the home bar: the sections the
/// role has, by name or by the words used for them; this month's matches by
/// team or league, each opening its own sheet; and the way to a player.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/format/timestamps.dart';
import '../../../l10n/app_localizations.dart';
import '../../competition/competition_providers.dart';
import '../admin_providers.dart';
import '../admin_sections.dart';
import '../admin_shell.dart';
import '../admin_tabs.dart';
import '../widgets/admin_ui_kit.dart';
import 'sections/fixtures_admin_section.dart';
import 'sections/owner_center_section.dart' show ownerSearchText;

/// What the panel is asked to open: a section, and for the players page the
/// name to look for.
typedef AdminSearchPick = ({AdminSection section, String? player});

/// The words a section is also found by.
List<String> adminSectionWords(AdminSection section) => switch (section) {
  AdminSection.owner => const <String>[
    'مفاتيح',
    'طوارئ',
    'صيانة',
    'وضع التطبيق',
    'إصدار التطبيق',
    'المشرفين',
    'الشعارات',
    'الغرف',
  ],
  AdminSection.dashboard => const <String>[],
  AdminSection.monthlyCompetitions => const <String>['موسم', 'شهر'],
  AdminSection.fixtures => const <String>['مباراة', 'إضافة مباراة'],
  AdminSection.resultsScoring => const <String>['نتيجة', 'نتائج', 'احتساب'],
  AdminSection.users => const <String>[
    'لاعب',
    'مستخدم',
    'تعليق حساب',
    'الأسماء المكررة',
    'الأجهزة المشتركة',
    'اللاعبون الجدد',
  ],
  AdminSection.announcements => const <String>['إعلان', 'رسالة للجميع'],
  AdminSection.support => const <String>['دعم', 'محادثات'],
  AdminSection.ledger => const <String>['حركة نقاط'],
  AdminSection.analytics => const <String>['إحصاءات', 'أرقام'],
  AdminSection.audit => const <String>['تدقيق', 'من غير'],
  AdminSection.errorLog => const <String>['أخطاء', 'أعطال'],
  AdminSection.champions => const <String>['بطل', 'تتويج', 'ترتيب', 'كأس'],
  AdminSection.h2hLeague => const <String>['مجموعات', 'صعود', 'هبوط'],
};

/// The sections the role has, in the tabs' order.
List<AdminSection> adminSearchSections({required bool owner}) => <AdminSection>[
  for (final AdminTab tab in adminTabs(owner: owner))
    if (tab != AdminTab.home) ...adminTabSections(tab, owner: owner),
];

class AdminSearchPage extends ConsumerStatefulWidget {
  const AdminSearchPage({super.key, required this.owner});

  /// Whether the signed-in admin holds an owner seat.
  final bool owner;

  @override
  ConsumerState<AdminSearchPage> createState() => _AdminSearchPageState();
}

class _AdminSearchPageState extends ConsumerState<AdminSearchPage> {
  /// How many matches are listed; a narrower search shows the rest.
  static const int _shown = 20;

  final TextEditingController _field = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _pick(AdminSection section, {String? player}) => Navigator.of(
    context,
  ).pop<AdminSearchPick>((section: section, player: player));

  /// The matches list over the search, with [fixture]'s sheet open; back
  /// returns to what was found.
  Future<void> _openMatch(String seasonId, SeasonFixtureCardDto fixture) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => Scaffold(
            key: const Key('admin.search.matchPage'),
            backgroundColor: context.tokens.background,
            appBar: AppBar(title: const Text('المباريات')),
            body: SafeArea(
              child: FixturesAdminSection(
                initialSeasonId: seasonId,
                openFixtureId: fixture.fixtureId,
                initialSearch: fixture.homeTeam,
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String query = _query.trim();
    final List<String> words = ownerSearchText(query).split(' ');
    final List<AdminSection> sections = <AdminSection>[
      for (final AdminSection section in adminSearchSections(
        owner: widget.owner,
      ))
        if (words.every(
          ownerSearchText(
            <String>[
              adminSectionLabel(section, l10n),
              ...adminSectionWords(section),
            ].join(' '),
          ).contains,
        ))
          section,
    ];
    return Scaffold(
      key: const Key('admin.search'),
      backgroundColor: context.tokens.background,
      appBar: AppBar(title: const Text('بحث')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            TextField(
              key: const Key('admin.search.field'),
              controller: _field,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'قسم أو فريق أو لاعب',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        key: const Key('admin.search.clear'),
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _field.clear();
                          setState(() => _query = '');
                        },
                      ),
                border: const OutlineInputBorder(),
              ),
              onChanged: (String value) => setState(() => _query = value),
            ),
            const SizedBox(height: AppSpacing.md),
            if (sections.isNotEmpty) ...<Widget>[
              const AdminSectionHeader(title: 'الأقسام'),
              for (final AdminSection section in sections)
                AdminSectionRow(
                  key: Key('admin.search.section.${section.name}'),
                  title: adminSectionLabel(section, l10n),
                  icon: section.icon,
                  onTap: () => _pick(section),
                ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (query.isNotEmpty) ...<Widget>[
              AdminSectionRow(
                key: const Key('admin.search.player'),
                title: 'ابحث عن لاعب',
                status: query,
                icon: Icons.person_search_rounded,
                onTap: () => _pick(AdminSection.users, player: query),
              ),
              const SizedBox(height: AppSpacing.md),
              const AdminSectionHeader(title: 'مباريات الشهر'),
              _matches(query),
            ],
          ],
        ),
      ),
    );
  }

  /// This month's matches holding [query], hidden and test ones too, read
  /// as the matches list reads them: only once something is typed.
  Widget _matches(String query) {
    final AsyncValue<List<SeasonDto>> months = ref.watch(
      monthlySeasonsProvider,
    );
    Widget failed(Object error, VoidCallback retry) => AdminFailureCard(
      key: const Key('admin.search.matches.failed'),
      title: 'تعذّر تحميل مباريات الشهر',
      error: error,
      onRetry: retry,
    );
    return months.when(
      loading: () => const AdminSkeletonRows(),
      error: (Object error, StackTrace _) =>
          failed(error, () => ref.invalidate(monthlySeasonsProvider)),
      data: (List<SeasonDto> list) {
        final String? seasonId = adminDefaultMonth(list);
        if (seasonId == null) return const Text('لا شهر بعد');
        return ref
            .watch(adminSeasonFixturesProvider(seasonId))
            .when(
              loading: () => const AdminSkeletonRows(),
              error: (Object error, StackTrace _) => failed(
                error,
                () => ref.invalidate(adminSeasonFixturesProvider(seasonId)),
              ),
              data: (List<SeasonFixtureCardDto> all) =>
                  _found(seasonId, all, adminSearchFold(query)),
            );
      },
    );
  }

  Widget _found(
    String seasonId,
    List<SeasonFixtureCardDto> all,
    String needle,
  ) {
    final List<SeasonFixtureCardDto> found = <SeasonFixtureCardDto>[
      for (final SeasonFixtureCardDto f in all)
        if (adminFixtureMatchesSearch(f, needle)) f,
    ];
    if (found.isEmpty) return const Text('لا مباراة تطابق البحث');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final SeasonFixtureCardDto f in found.take(_shown))
          AdminSectionRow(
            key: Key('admin.search.match.${f.fixtureId}'),
            title: '${f.homeTeam ?? 'غير محدد'} × ${f.awayTeam ?? 'غير محدد'}',
            status: <String>[
              f.kickoffAt == null
                  ? 'موعد غير محدد'
                  : formatTimestamp(context, f.kickoffAt!),
              if (f.hidden) 'مخفية',
              if (f.isTest) 'تجريبية',
            ].join(' · '),
            icon: Icons.sports_soccer_rounded,
            onTap: () => unawaited(_openMatch(seasonId, f)),
          ),
        if (found.length > _shown)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text('و${found.length - _shown} أخرى: ضيّق البحث'),
          ),
      ],
    );
  }
}
