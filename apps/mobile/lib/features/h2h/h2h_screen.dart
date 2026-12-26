/// The head-to-head league tab (دوري المواجهات, migration 0100).
///
/// Everything drawn here is the server's: the state of the month, each
/// round's phase (`open` for the next one), its opponent, points and result,
/// the table's order and numbers, the two zones and the days left
/// (`GET /me/h2h-league`). The client names them and nothing else -- it
/// never sorts, sums or decides a result (Axioms 2/5). The device clock
/// only counts down to a kickoff the server sent.
///
/// Before the caller holds a seat (the league has not opened, the draw is
/// still to come, or they are outside it) the tab explains why, shows the
/// Elite Cup board and lists the rules. Once seated it shows the division
/// card, then one of five sections: the match that matters now, the group's
/// table, the rounds, every match of a round in the group, and the Elite
/// Cup board. The rules are one tap away in the header.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_breakpoints.dart';
import '../../core/design/app_radius.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/ui/app_card.dart';
import '../../core/ui/app_tab_header.dart';
import '../../core/ui/segmented_pills.dart';
import '../competition/widgets/async_list_view.dart';
import 'chat/h2h_chat_screen.dart';
import 'chat/h2h_chat_texts.dart';
import 'h2h_plan_rules.dart';
import 'h2h_providers.dart';
import 'h2h_texts.dart';
import 'widgets/h2h_cup_board.dart';
import 'widgets/h2h_division_card.dart';
import 'widgets/h2h_elite_tables.dart';
import 'widgets/h2h_group_matches.dart';
import 'widgets/h2h_next_match.dart';
import 'widgets/h2h_parts.dart';
import 'widgets/h2h_rounds.dart';
import 'widgets/h2h_table.dart';

/// The المواجهات tab.
class H2hScreen extends ConsumerStatefulWidget {
  /// Creates the tab.
  const H2hScreen({
    this.onOpenMatches,
    this.now,
    this.initialSection = 0,
    super.key,
  });

  /// Opens the matches tab (the shell's), where a round's fixtures are
  /// predicted. Null hides the button.
  final VoidCallback? onOpenMatches;

  /// The clock the countdown reads; the device's when null.
  final DateTime Function()? now;

  /// The section a seated month opens on: 0 the match, 1 the table, 2 the
  /// rounds, 3 every match of a round in the group, 4 the Elite Cup board.
  final int initialSection;

  @override
  ConsumerState<H2hScreen> createState() => _H2hScreenState();
}

class _H2hScreenState extends ConsumerState<H2hScreen> {
  late int _section = widget.initialSection.clamp(
    0,
    h2hSectionLabels.length - 1,
  );

  /// The standings section shows every group of the month, not the caller's
  /// own alone.
  bool _eliteView = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // The tab's name at the start, like every tab (UI-20).
      appBar: AppTabHeader(
        title: const Text(h2hTitle, key: Key('h2h.title')),
        actions: <Widget>[
          if (ref.watch(myH2hLeagueProvider).value?.state == 'open')
            IconButton(
              key: const Key('h2h.chatButton'),
              tooltip: h2hChatTitle,
              icon: const Icon(Icons.forum_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const H2hChatScreen(),
                ),
              ),
            ),
          IconButton(
            key: const Key('h2h.rulesButton'),
            tooltip: 'كيف يعمل الدوري؟',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => showH2hRules(
              context,
              monthStart: ref.read(myH2hLeagueProvider).value?.monthStart,
            ),
            // NK172_042
          ),
        ],
      ),
      // The shell's bottom bar floats over the page (`extendBody`), so the
      // list stops above it -- the same SafeArea the other tabs use.
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myH2hLeagueProvider);
            ref.invalidate(h2hCupBoardProvider);
            try {
              await ref.read(myH2hLeagueProvider.future);
            } on Object {
              // The failure shows through the page; the pull still ends.
            }
          },
          child: AsyncObjectView<MyH2hLeagueDto>(
            value: ref.watch(myH2hLeagueProvider),
            onRetry: () => ref.invalidate(myH2hLeagueProvider),
            builder: (BuildContext context, MyH2hLeagueDto league) => ListView(
              key: const Key('h2h.list'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                104,
              ),
              children: <Widget>[
                // NK336_02: the cup lives in its section; no card on top.
                if (league.state == 'open')
                  ..._openMonth(league)
                else
                  ..._waiting(league),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A month without a seat for the caller: why, the Elite Cup board, then
  /// the rules.
  List<Widget> _waiting(MyH2hLeagueDto league) => <Widget>[
    _StateCard(league: league),
    const SizedBox(height: AppSpacing.lg),
    // NK316_02
    const H2hCupBoardView(),
    AppCard(
      key: const Key('h2h.rules'),
      child: H2hRulesList(monthStart: league.monthStart, withTitle: true),
    ),
    // NK172_045
  ];

  /// The standings section. From the elite draw a switch picks the caller's
  /// own group or every group of the month (every player may read those).
  Widget _tableSection(MyH2hLeagueDto league) {
    if (!h2hUsesEliteDraw(league.monthStart)) {
      return H2hTable(league: league);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SegmentedPills(
          key: const Key('h2h.tableView'),
          labels: const <String>['جدول مجموعتي', 'كل المجموعات'],
          selectedIndex: _eliteView ? 1 : 0,
          keyPrefix: 'h2h.tableView',
          onSelected: (int index) => setState(() => _eliteView = index == 1),
        ),
        const SizedBox(height: AppSpacing.md),
        if (_eliteView) const H2hEliteTables() else H2hTable(league: league),
      ],
    );
  }

  /// The caller's seated month: the card, the five sections, the one
  /// chosen.
  List<Widget> _openMonth(MyH2hLeagueDto league) => <Widget>[
    // NKscr04a: the full card only on «مواجهتي». Every other section
    // leads with one compact line: the group, the place and the gap.
    if (_section == 0)
      H2hDivisionCard(league: league)
    else
      H2hDivisionLine(league: league),
    const SizedBox(height: AppSpacing.md),
    SegmentedPills(
      key: const Key('h2h.sections'),
      labels: h2hSectionLabels,
      selectedIndex: _section,
      keyPrefix: 'h2h.section',
      onSelected: (int index) => setState(() => _section = index),
    ),
    const SizedBox(height: AppSpacing.lg),
    switch (_section) {
      0 => H2hNextMatch(
        league: league,
        now: widget.now ?? DateTime.now,
        onOpenMatches: widget.onOpenMatches,
      ),
      1 => _tableSection(league),
      2 => H2hRoundsList(league: league),
      3 => H2hGroupMatches(league: league),
      _ => const H2hCupBoardView(),
    },
  ];
}

/// One compact line of the division (NKscr04a): the group's name, the
/// caller's place and his points. It repeats nothing the table below it
/// says, and takes one row instead of a third of the screen.
class H2hDivisionLine extends StatelessWidget {
  const H2hDivisionLine({required this.league, super.key});

  final MyH2hLeagueDto league;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final int level = league.division ?? 4;
    final int group = league.groupIndex ?? 0;
    final bool elite = h2hUsesEliteDraw(league.monthStart);
    final String name = elite
        ? h2hGroupTitle(league.monthStart, level, group)
        : (level >= 4 || group > 0
              ? '${h2hDivisionName(level)} · ${h2hGroupName(group)}'
              : h2hDivisionName(level));
    final bool ranked = league.myRank > 0 && h2hAnyPlayed(league);
    final H2hStandingDto? me = h2hMyStanding(league);
    final int count = league.standings.length;
    final String place = ranked
        ? 'مركزك ${h2hRankLabel(league.myRank, count)}'
        : 'لم يتحدد الترتيب بعد';
    final String points = me == null ? '' : ' · ${me.leaguePoints} ن';
    return Semantics(
      container: true,
      label: '$name، $place$points',
      child: ExcludeSemantics(
        child: Container(
          key: const Key('h2h.divisionLine'),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: t.surfaceElevated,
            borderRadius: AppRadius.brMd,
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.shield_rounded, color: t.primaryText, size: 18),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(
                    color: t.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                flex: 2,
                child: Text(
                  '$place$points',
                  key: const Key('h2h.divisionLine.place'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the rules as a sheet over the tab.
Future<void> showH2hRules(BuildContext context, {String? monthStart}) {
  return showModalBottomSheet<void>(
    // NK172_043
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: AppBreakpoints.tablet),
    builder: (BuildContext context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          key: const Key('h2h.rulesSheet'),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.sm,
            AppSpacing.xl,
            AppSpacing.xl,
          ),
          child: H2hRulesList(monthStart: monthStart, withTitle: true),
        ),
        // NK172_044
      ),
    ),
  );
}

/// Why the caller has no seat this month.
class _StateCard extends StatelessWidget {
  const _StateCard({required this.league});

  final MyH2hLeagueDto league;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final ({String title, String body}) message = h2hStateMessage(
      league.state,
      league.startsOn,
    );
    return AppCard(
      key: Key('h2h.state.${league.state}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.shield_rounded, color: t.goldAccent, size: 28),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  h2hLeagueName,
                  style: context.text.titleMedium?.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            message.title,
            key: const Key('h2h.state.title'),
            style: context.text.titleSmall?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            message.body,
            style: context.text.bodyMedium?.copyWith(color: t.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// The rules, numbered.
class H2hRulesList extends StatelessWidget {
  /// Creates the list, under its title when [withTitle].
  const H2hRulesList({this.withTitle = false, this.monthStart, super.key});

  /// Whether the list carries its own title.
  final bool withTitle;

  /// The month whose rules are being explained.
  final String? monthStart;
  // NK172_046

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final rules = monthStart == null
        ? h2hRules
        : h2hPlanRulesForMonth(monthStart!);
    return Column(
      // NK172_047
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (withTitle)
          Text(
            'كيف يعمل الدوري؟',
            style: context.text.titleSmall?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        for (int i = 0; i < rules.length; i++) ...<Widget>[
          // NK172_048
          const SizedBox(height: AppSpacing.sm),
          Row(
            key: Key('h2h.rule.${i + 1}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${i + 1}.',
                style: context.text.bodyMedium?.copyWith(
                  color: t.primaryText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  rules[i],
                  // NK172_049
                  style: context.text.bodyMedium?.copyWith(
                    color: t.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
