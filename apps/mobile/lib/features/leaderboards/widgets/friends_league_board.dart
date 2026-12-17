/// The friends' league tab of the leaderboard (phase 2 of the plan): the
/// month's board of the player's own league, ranked among its members by
/// the server with the month board's points, a one-tap invitation link,
/// and -- before any league -- a start with the two ways in.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/time/riyadh_day_turnover.dart';
import '../../../core/ui/segmented_pills.dart';
import '../../friend_duels/create_friend_duel_screen.dart';
import '../../friend_duels/friend_duel_screen.dart';
import '../../friend_duels/friend_duels_list.dart';
import '../../groups/create_group_screen.dart';
import '../../groups/group_members_screen.dart';
import '../../groups/group_system_options.dart';
import '../../groups/groups_providers.dart';
import '../../groups/join_group_screen.dart';
import '../../groups/league_invite.dart';
import '../../groups/league_invite_sheet.dart';
import '../../groups/league_standings_text.dart';
import '../group_duel_providers.dart';
import '../week_keys.dart';
import 'group_duel_day_board.dart';
import 'group_duel_standings_board.dart';
import 'group_duel_today_card.dart'; // widgets/group_duel_today_card
import 'day_navigator.dart';
import 'fixture_standings_board.dart';
import 'week_standings_board.dart';

/// The tab's body for the month contest [seasonId].
class FriendsLeagueBoard extends ConsumerStatefulWidget {
  /// Creates the board.
  const FriendsLeagueBoard({
    required this.seasonId,
    required this.keyPrefix,
    this.myDisplayName,
    this.myUserId,
    this.monthFirstDay,
    this.monthLastDay,
    this.now,
    this.share,
    super.key,
  });

  /// The month contest.
  final String seasonId;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// The viewer's name, the fallback to find their row.
  final String? myDisplayName;

  /// The viewer's user id: how a week board finds their row.
  final String? myUserId;

  /// The month contest's first Riyadh day, a day key; the month of now when
  /// null. With [monthLastDay] it bounds the days of a daily league.
  final DateTime? monthFirstDay;

  /// The month contest's last Riyadh day, a day key.
  final DateTime? monthLastDay;

  /// Replaces the clock in tests.
  final DateTime Function()? now;

  /// Hands the standings text to the system share sheet; a test replaces it
  /// to read the text.
  final Future<void> Function(String text)? share;

  @override
  ConsumerState<FriendsLeagueBoard> createState() => _FriendsLeagueBoardState();
}

class _FriendsLeagueBoardState extends ConsumerState<FriendsLeagueBoard> {
  String? _groupId;

  /// The week shown on a weekly league: null is the week of now.
  String? _week;

  /// The day shown on a daily league: null is the latest day.
  DateTime? _day;

  /// A duels league: 0 is the standings, 1 the day's duels.
  int _duelsView = 0;

  Future<void> _open(Widget screen) async {
    await Navigator.of(
      context,
    ).push<Object?>(MaterialPageRoute<Object?>(builder: (_) => screen));
    if (mounted) ref.invalidate(myGroupsProvider);
  }

  /// The week bar and the members' board of a weekly league (sqd06). The bar
  /// stops at the week the league was made and at the week of now; the server
  /// owns every other rule about weeks.
  List<Widget> _weeklyBoard(GroupDto group, String k) {
    final String current = WeekKeys.mondayKeyOf(DateTime.now());
    final String made = WeekKeys.mondayKeyOf(
      DateTime.tryParse(group.createdAt) ?? DateTime.now(),
    );
    final String first = made.compareTo(current) > 0 ? current : made;
    final String shown = _week ?? current;
    return <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: WeekNavigator(
          week: shown,
          currentWeek: current,
          firstWeek: first,
          keyPrefix: '$k.week',
          onSelected: (String week) => setState(() => _week = week),
        ),
      ),
      Expanded(
        child: WeekStandingsBoard(
          key: ValueKey<String>('$k.weekBoard.${group.id}.$shown'),
          week: shown,
          groupId: group.id,
          keyPrefix: k,
          myUserId: widget.myUserId,
          myDisplayName: widget.myDisplayName,
          showHeader: true,
        ),
      ),
    ];
  }

  /// The duels of one day and the cycle's standings, of a `duels`
  /// league (sqd08e). The bar walks the days like the daily
  /// league's, and the server owns every other rule.
  List<Widget> _duelsBoard(GroupDto group, String k) {
    final DateTime now = widget.now?.call() ?? DateTime.now();
    final DateTime today = RiyadhDayTurnover.dayKeyOf(now);
    final DateTime made = RiyadhDayTurnover.dayKeyOf(
      DateTime.tryParse(group.createdAt) ?? now,
    );
    DateTime first = made.isAfter(today) ? today : made;
    if (first.isAfter(today)) first = today;
    DateTime shown = _day ?? today;
    if (shown.isBefore(first)) shown = first;
    if (shown.isAfter(today)) shown = today;
    // NKfr01a: today's opponent, then one view at a time.
    return <Widget>[
      GroupDuelTodayCard(
        groupId: group.id,
        day: today,
        myUserId: widget.myUserId,
        keyPrefix: '$k.today',
      ),
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: SegmentedPills(
          keyPrefix: '$k.view',
          labels: const <String>['الترتيب', 'المواجهات'],
          selectedIndex: _duelsView,
          onSelected: (int view) => setState(() => _duelsView = view),
        ),
      ),
      if (_duelsView == 0)
        GroupDuelStandingsBoard(
          groupId: group.id,
          keyPrefix: '$k.standings',
          myUserId: widget.myUserId,
          embedded: true,
        )
      else
        GroupDuelDayBoard(
          groupId: group.id,
          day: shown,
          firstDay: first,
          lastDay: today,
          keyPrefix: '$k.duels',
          embedded: true,
          showMine: false,
          myUserId: widget.myUserId, // NKsqd10n7
          onSelected: (DateTime day) =>
              setState(() => _day = day == today ? null : day),
        ),
    ];
  }

  /// The days a daily league walks and the one on screen (NKwag02b): the
  /// bar's first and last day, and the day shown, which a null `_day`
  /// leaves at the last. The board and the share text both read it.
  ({DateTime first, DateTime last, DateTime shown}) _dailySpan(GroupDto group) {
    final DateTime now = widget.now?.call() ?? DateTime.now();
    final DateTime today = RiyadhDayTurnover.dayKeyOf(now);
    final DateTime opens =
        widget.monthFirstDay ?? DateTime(today.year, today.month);
    final DateTime closes =
        widget.monthLastDay ?? DateTime(today.year, today.month + 1, 0);
    final DateTime made = RiyadhDayTurnover.dayKeyOf(
      DateTime.tryParse(group.createdAt) ?? now,
    );
    final DateTime last = today.isAfter(closes) ? closes : today;
    DateTime first = made.isAfter(opens) ? made : opens;
    if (first.isAfter(last)) first = last;
    DateTime shown = _day ?? last;
    if (shown.isBefore(first)) shown = first;
    if (shown.isAfter(last)) shown = last;
    return (first: first, last: last, shown: shown);
  }

  /// The day bar and the members' board of a daily league (sqd07). The bar
  /// walks the days of the month contest, as the "today" tab does, from the
  /// day the league was made to today; the server sums the day.
  List<Widget> _dailyBoard(GroupDto group, String k) {
    final (:first, :last, :shown) = _dailySpan(group);
    return <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: DayNavigator(
          day: shown,
          firstDay: first,
          lastDay: last,
          keyPrefix: '$k.day',
          // The latest day is kept as null, so it follows the clock.
          onSelected: (DateTime day) =>
              setState(() => _day = day == last ? null : day),
        ),
      ),
      Expanded(
        child: FixtureStandingsBoard(
          key: ValueKey<String>('$k.dayBoard.${group.id}.$shown'),
          seasonId: widget.seasonId,
          groupId: group.id,
          day: shown,
          keyPrefix: k,
          myDisplayName: widget.myDisplayName,
          showHeader: true,
          emptyMessage: 'لم يسجّل أعضاء هذه الشلة نقاطاً في هذا اليوم بعد.',
        ),
      ),
    ];
  }

  /// The standings on screen as WhatsApp text, or null while the board is
  /// not loaded or has no rows (NKwag02c). It reads the providers the boards
  /// on screen read, so the text is the board as the server ranked it, for the
  /// period shown; nothing is ranked here.
  String? _standingsText(GroupDto group) {
    // NKwag03a: a duels league shares its cycle standings, by league
    // points, while they are on screen.
    if (group.system == duelsGroupSystem) return _duelsStandingsText(group);
    final DateTime now = widget.now?.call() ?? DateTime.now();
    final DateTime today = RiyadhDayTurnover.dayKeyOf(now);
    final String period;
    final List<LeagueStandingLine> lines;
    if (group.system == weeklyGroupSystem) {
      final String week = _week ?? WeekKeys.mondayKeyOf(DateTime.now());
      final WeekBoardDto? board = _loaded(
        ref.watch(groupWeekBoardProvider((groupId: group.id, week: week))),
      );
      if (board == null) return null;
      period = leagueWeekLabel(week);
      lines = <LeagueStandingLine>[
        for (final WeekBoardEntryDto e in board.entries)
          LeagueStandingLine(
            rank: e.rank,
            name: e.displayName,
            score: '${e.points}',
          ),
      ];
    } else if (group.system == dailyGroupSystem) {
      final DateTime day = _dailySpan(group).shown;
      final FixtureLeaderboardDto? board = _loaded(
        ref.watch(
          groupDayBoardProvider((
            groupId: group.id,
            seasonId: widget.seasonId,
            day: day,
          )),
        ),
      );
      if (board == null) return null;
      period = leagueDayLabel(day, isToday: day == today);
      lines = _fixtureLines(board);
    } else {
      final FixtureLeaderboardDto? board = _loaded(
        ref.watch(
          groupMonthBoardProvider((
            groupId: group.id,
            seasonId: widget.seasonId,
          )),
        ),
      );
      if (board == null) return null;
      period = leagueMonthLabel(widget.monthFirstDay ?? today);
      lines = _fixtureLines(board);
    }
    return leagueStandingsText(
      groupName: group.name,
      periodLabel: period,
      lines: lines,
      inviteLink: leagueLinkFor(group.inviteCode),
    );
  }

  /// The cycle's standings of a duels league as WhatsApp text, or null off the
  /// standings view and while they are not loaded (NKwag03b). The rows are the
  /// server's: the place, the league points and the record.
  String? _duelsStandingsText(GroupDto group) {
    if (_duelsView != 0) return null;
    final GroupDuelStandingsDto? standings = _loaded<GroupDuelStandingsDto?>(
      ref.watch(groupDuelStandingsProvider((groupId: group.id, cycleNo: null))),
    );
    if (standings == null) return null;
    return leagueStandingsText(
      groupName: group.name,
      periodLabel: leagueCycleLabel(standings.cycleNo),
      lines: <LeagueStandingLine>[
        for (final GroupDuelStandingRowDto row in standings.rows)
          LeagueStandingLine(
            rank: row.rank,
            name: row.name ?? '',
            score:
                '${row.leaguePoints} نقاط دوري · فوز ${row.wins} · '
                'تعادل ${row.draws} · خسارة ${row.losses}',
          ),
      ],
      inviteLink: leagueLinkFor(group.inviteCode),
    );
  }

  /// Hands [text] to the system share sheet, or to the test's stand-in.
  Future<void> _shareStandings(String text) async {
    final Future<void> Function(String text)? custom = widget.share;
    if (custom != null) return custom(text);
    await SharePlus.instance.share(ShareParams(text: text));
  }

  /// By the link, or by finding a player by name (decided 2026-10-07).
  Future<void> _invite(GroupDto group) => showLeagueInviteSheet(context, group);

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String k = widget.keyPrefix;
    return ref
        .watch(myGroupsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: TextButton(
              key: Key('$k.retry'),
              onPressed: () => ref.invalidate(myGroupsProvider),
              child: const Text('تعذّر تحميل شلّاتك. أعد المحاولة.'),
            ),
          ),
          data: (mine) {
            if (mine.groups.isEmpty) {
              return _StartLeague(
                keyPrefix: k,
                onCreate: () => unawaited(_open(const CreateGroupScreen())),
                onJoin: () => unawaited(_open(const JoinGroupScreen())),
              );
            }
            final MyGroupEntryDto entry = <MyGroupEntryDto>[
              for (final MyGroupEntryDto e in mine.groups)
                if (e.group.id == _groupId) e,
              mine.groups.first,
            ].first;
            final GroupDto group = entry.group;
            final String? systemLabel = group.system == GroupDto.defaultSystem
                ? null
                : groupSystemLabel(group.system);
            final String systemSuffix = systemLabel == null
                ? ''
                : ' \u00b7 $systemLabel';
            // NKsqd10j1
            // NKwag02d: the share button's text; null while nothing shows.
            final String? standingsText = _standingsText(group);
            final List<Widget> sections = <Widget>[
              // NKfr01b: the leagues, and a new one at the end.
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(
                  children: <Widget>[
                    for (final MyGroupEntryDto e in mine.groups)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.xs,
                        ),
                        child: ChoiceChip(
                          key: Key('$k.group.${e.group.id}'),
                          label: Text(e.group.name),
                          selected: e.group.id == group.id,
                          onSelected: (_) => setState(() {
                            _groupId = e.group.id;
                            _week = null;
                            _day = null;
                            _duelsView = 0;
                          }),
                        ),
                      ),
                    ActionChip(
                      key: Key('$k.create'),
                      avatar: const Icon(Icons.add_rounded),
                      label: const Text('شلة جديدة'),
                      onPressed: () =>
                          unawaited(_open(const CreateGroupScreen())),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${group.name} · ${group.memberCount} أعضاء$systemSuffix',
                        key: Key('$k.name'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleSmall?.copyWith(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    // Members, and leaving or deleting the league
                    // (audit M-26, batch 141).
                    IconButton(
                      key: Key('$k.members'),
                      tooltip: 'الأعضاء',
                      onPressed: () => unawaited(
                        _open(
                          GroupMembersScreen(
                            group: group,
                            isOwner: entry.role == 'owner',
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.groups_rounded),
                    ),
                    TextButton.icon(
                      key: Key('$k.invite'),
                      onPressed: () => unawaited(_invite(group)),
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('ادعُ'),
                    ),
                    // NKfr01c
                  ],
                ),
              ),
              // NKwag02e: the button has its own row, because the row above
              // is full on a narrow screen with large text.
              if (standingsText != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      key: Key('$k.share'),
                      onPressed: () =>
                          unawaited(_shareStandings(standingsText)),
                      icon: const Icon(Icons.ios_share_rounded),
                      label: const Text('شارك الترتيب'),
                    ),
                  ),
                ),
              FriendDuelsEntry(
                key: ValueKey<String>('$k.duels.entry.${group.id}'),
                onOpen: (duel) => unawaited(
                  _open(FriendDuelScreen(groupId: group.id, duelId: duel.id)),
                ),
                onCreate: () =>
                    unawaited(_open(CreateFriendDuelScreen(groupId: group.id))),
                groupId: group.id,
                keyPrefix: k,
              ),
              if (group.system == weeklyGroupSystem)
                ..._weeklyBoard(group, k)
              else if (group.system == dailyGroupSystem)
                ..._dailyBoard(group, k)
              else if (group.system == duelsGroupSystem)
                ..._duelsBoard(group, k)
              else
                Expanded(
                  child: FixtureStandingsBoard(
                    key: ValueKey<String>('$k.board.${group.id}'),
                    seasonId: widget.seasonId,
                    groupId: group.id,
                    keyPrefix: k,
                    myDisplayName: widget.myDisplayName,
                    showHeader: true,
                    emptyMessage:
                        'لم يسجّل أعضاء هذه الشلة نقاطاً هذا الشهر بعد.',
                  ),
                ),
            ];
            // NKsqd10j2: a duels group scrolls as one page. Its two boards
            // were squeezed out of a short screen by the rows above them.
            if (group.system == duelsGroupSystem) {
              return ListView(
                key: Key('$k.duelsGroup.scroll'),
                // NKfr01d: the last row clears the bottom bar.
                padding: EdgeInsets.only(
                  bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
                ),
                children: sections,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: sections,
            );
          },
        );
  }
}

/// What a board has loaded: its value, or null while it loads, failed or
/// has none (NKwag02g). The share button shows only for a loaded board.
T? _loaded<T>(AsyncValue<T> state) => switch (state) {
  AsyncData<T>(:final value) => value,
  _ => null,
};

/// The lines of a month's or a day's board, in the order the server ranked
/// them.
List<LeagueStandingLine> _fixtureLines(FixtureLeaderboardDto board) =>
    <LeagueStandingLine>[
      for (final FixtureLeaderboardEntryDto e in board.entries)
        LeagueStandingLine(
          rank: e.rank,
          name: e.displayName,
          score: '${e.totalPoints}',
        ),
    ];

/// Before any league: what it is and the two ways in.
class _StartLeague extends StatelessWidget {
  const _StartLeague({
    required this.keyPrefix,
    required this.onCreate,
    required this.onJoin,
  });

  final String keyPrefix;
  final VoidCallback onCreate;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    return ListView(
      key: Key('$keyPrefix.start'),
      padding: const EdgeInsets.all(AppSpacing.md),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: AppRadius.brCard,
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'شلة النخبة',
                style: text.titleMedium?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'ترتيب خاص بك وبمن تدعوهم، بنقاط الشهر نفسها. أنشئ شلة '
                'وأرسل رابطها، فينضم صديقك بضغطة.',
                style: text.bodyMedium?.copyWith(color: tokens.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                key: Key('$keyPrefix.start.create'),
                onPressed: onCreate,
                child: const Text('أنشئ شلة'),
              ),
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton(
                key: Key('$keyPrefix.start.join'),
                onPressed: onJoin,
                child: const Text('عندي رمز شلة'),
              ),
            ],
          ),
        ),
        // NKwag04b: for whoever runs a predictions group in WhatsApp.
        const SizedBox(height: AppSpacing.md),
        Container(
          key: Key('$keyPrefix.start.whatsapp'),
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: AppRadius.brCard,
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'عندكم توقعات في الواتساب؟',
                style: text.titleMedium?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'انقل لاعبي جروبك إلى شلة: ينضمون برابط واحد، وتُحسب '
                'نقاطهم وترتيبهم عنك، فتلصق الترتيب في الجروب بضغطة '
                'بدل الفرز اليدوي.',
                style: text.bodyMedium?.copyWith(color: tokens.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                key: Key('$keyPrefix.start.whatsapp.create'),
                onPressed: onCreate,
                child: const Text('أنشئ شلة لجروبك'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
