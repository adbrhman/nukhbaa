/// The friends' league tab of the leaderboard: the player's own leagues,
/// each a card over tabs -- the standings, the day's duels of a `duels`
/// league and the challenge rooms -- with the viewer's own line of the
/// board on screen and, before any league or while an invitation waits,
/// the way in with the invitations on top (NKfrc01).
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
import '../../friend_duels/friend_duel_providers.dart';
import '../../friend_duels/friend_duel_screen.dart';
import '../../friend_duels/friend_duel_texts.dart';
import '../../friend_duels/friend_duels_list.dart';
import '../../groups/create_group_screen.dart';
import '../../groups/group_invitations.dart';
import '../../groups/group_members_screen.dart';
import '../../groups/group_system_options.dart';
import '../../groups/groups_providers.dart';
import '../../groups/join_group_screen.dart';
import '../../groups/league_invite.dart';
import '../../groups/league_invite_sheet.dart';
import '../../groups/league_standings_text.dart';
import '../../history/prediction_history_providers.dart';
import '../group_duel_providers.dart';
import '../group_duel_texts.dart';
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

  /// The tab on screen (NKfrc01): 0 the standings, 1 the day's duels of
  /// a `duels` league, and the rooms last.
  int _view = 0;

  Future<void> _open(Widget screen) async {
    await Navigator.of(
      context,
    ).push<Object?>(MaterialPageRoute<Object?>(builder: (_) => screen));
    if (mounted) ref.invalidate(myGroupsProvider);
  }

  /// Opens [screen] and reads the rooms again on the way back (NKfrc01:
  /// the tab keeps no sheet that re-read them at each opening).
  Future<void> _openRooms(GroupDto group, Widget screen) async {
    await _open(screen);
    if (mounted) ref.invalidate(friendDuelsProvider(group.id));
  }

  /// The standings tab (NKfrc01): the viewer's own line of the board on
  /// screen, the board itself, and -- outside the duels system -- the note
  /// of the period under it. [embedded] is true inside a page that scrolls.
  Widget _standingsTab(
    GroupDto group,
    String k, {
    required bool embedded,
    bool showStatus = true, // NKpg01a
  }) {
    // Outside the duels system the board's own summary card already says the
    // place, the points and the gap: this line only speaks for a viewer the
    // board does not rank, so the same numbers are never drawn twice.
    // NKpg01a: a page that scrolls as one carries the line in its header.
    final Widget? status = showStatus
        ? _myStatusCard(
            group,
            k,
            onlyUnranked: group.system != duelsGroupSystem,
          )
        : null;
    if (group.system == duelsGroupSystem) {
      // A duels league under six members has no cycle: the design's own
      // words, instead of a board that can only say it is empty.
      if (group.memberCount < 6) {
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'المواجهة اليومية تبدأ من اليوم التالي لاكتمال 6 أعضاء. '
            'أنتم ${group.memberCount} الآن.',
            key: Key('$k.needsSix'),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.tokens.textSecondary),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: embedded ? MainAxisSize.min : MainAxisSize.max,
        children: <Widget>[
          if (status != null) status,
          if (embedded)
            GroupDuelStandingsBoard(
              groupId: group.id,
              keyPrefix: '$k.standings',
              myUserId: widget.myUserId,
              embedded: true,
            )
          else
            Expanded(
              child: GroupDuelStandingsBoard(
                groupId: group.id,
                keyPrefix: '$k.standings',
                myUserId: widget.myUserId,
              ),
            ),
        ],
      );
    }
    final Widget board;
    final String periodNote;
    if (group.system == weeklyGroupSystem) {
      final String current = WeekKeys.mondayKeyOf(DateTime.now());
      final String made = WeekKeys.mondayKeyOf(
        DateTime.tryParse(group.createdAt) ?? DateTime.now(),
      );
      final String first = made.compareTo(current) > 0 ? current : made;
      final String shown = _week ?? current;
      board = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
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
        ],
      );
      periodNote = 'من لم يسجّل نقاطاً هذا الأسبوع لا يظهر.';
    } else if (group.system == dailyGroupSystem) {
      final (:first, :last, :shown) = _dailySpan(group);
      board = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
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
        ],
      );
      periodNote = 'من لم يسجّل نقاطاً هذا اليوم لا يظهر.';
    } else {
      board = FixtureStandingsBoard(
        key: ValueKey<String>('$k.board.${group.id}'),
        seasonId: widget.seasonId,
        groupId: group.id,
        keyPrefix: k,
        myDisplayName: widget.myDisplayName,
        showHeader: true,
        emptyMessage: 'لم يسجّل أعضاء هذه الشلة نقاطاً هذا الشهر بعد.',
      );
      periodNote = 'من لم يسجّل نقاطاً هذا الشهر لا يظهر.';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (status != null) status,
        Expanded(child: board),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Text(
            periodNote,
            key: Key('$k.periodNote'),
            style: context.text.bodySmall?.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  /// The day tab of a `duels` league (NKfrc01): the day's duels, with the
  /// bar that walks the days. The server owns every other rule.
  Widget _dayTab(GroupDto group, String k) {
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
    return GroupDuelDayBoard(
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
    );
  }

  /// The viewer's own line of the board on screen, as a card above it
  /// (NKfrc01), or null while the board is not loaded or the viewer cannot
  /// be told from the rows.
  Widget? _myStatusCard(GroupDto group, String k, {bool onlyUnranked = false}) {
    final ({String headline, String? detail})? status = _myStatus(group);
    if (status == null) return null;
    if (onlyUnranked && status.headline != _notRankedLine) return null;
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: tokens.surfaceElevated,
          borderRadius: AppRadius.brCard,
          border: Border.all(color: tokens.primaryText),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              status.headline,
              key: Key('$k.meStatus'),
              style: context.text.titleSmall?.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (status.detail != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                status.detail!,
                key: Key('$k.meStatus.detail'),
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The viewer's rank and points from the same rows the board on screen
  /// shows, and the gap to the place above (NKfrc01). Nothing is ranked
  /// here: the server's rows are read as they came.
  ({String headline, String? detail})? _myStatus(GroupDto group) {
    if (group.system == duelsGroupSystem) {
      final GroupDuelStandingsDto? standings = _loaded<GroupDuelStandingsDto?>(
        ref.watch(
          groupDuelStandingsProvider((groupId: group.id, cycleNo: null)),
        ),
      );
      if (standings == null) return null;
      return _statusOf(
        rows: <_StatusRow>[
          for (final GroupDuelStandingRowDto row in standings.rows)
            _StatusRow(
              id: row.userId,
              name: row.name,
              rank: row.rank,
              points: row.leaguePoints,
            ),
        ],
        byId: widget.myUserId,
        byName: widget.myDisplayName,
        brief: true,
      );
    }
    if (group.system == weeklyGroupSystem) {
      final String week = _week ?? WeekKeys.mondayKeyOf(DateTime.now());
      final WeekBoardDto? board = _loaded(
        ref.watch(groupWeekBoardProvider((groupId: group.id, week: week))),
      );
      if (board == null) return null;
      return _statusOf(
        rows: <_StatusRow>[
          for (final WeekBoardEntryDto e in board.entries)
            _StatusRow(
              id: e.userId,
              name: e.displayName,
              rank: e.rank,
              points: e.points,
            ),
        ],
        byId: widget.myUserId,
        byName: widget.myDisplayName,
      );
    }
    // The month's and the day's boards rank by participant id, which the
    // viewer's own predictions carry, not by user id.
    final FixtureLeaderboardDto? board = _loaded(
      ref.watch(
        group.system == dailyGroupSystem
            ? groupDayBoardProvider((
                groupId: group.id,
                seasonId: widget.seasonId,
                day: _dailySpan(group).shown,
              ))
            : groupMonthBoardProvider((
                groupId: group.id,
                seasonId: widget.seasonId,
              )),
      ),
    );
    if (board == null) return null;
    final String? myParticipantId = _myParticipantIdIn(
      ref.watch(myFixturePredictionsProvider).value ??
          const <FixturePredictionDto>[],
      widget.seasonId,
    );
    return _statusOf(
      rows: <_StatusRow>[
        for (final FixtureLeaderboardEntryDto e in board.entries)
          _StatusRow(
            id: e.participantId,
            name: e.displayName,
            rank: e.rank,
            points: e.totalPoints,
          ),
      ],
      byId: myParticipantId,
      byName: widget.myDisplayName,
    );
  }

  /// The days a daily league walks and the one on screen (NKwag02b): the
  /// bar's first and last day, and the day shown, which a null `_day`
  /// leaves at the last. The board and the share text both read it;
  /// NKfrc01: so do the viewer's own line and the standings tab.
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

  /// The cycle's standings of a duels league as WhatsApp text, or null while
  /// they are not loaded (NKwag03b; NKfrc01: the league card keeps the
  /// share whatever tab is on screen). The rows are the server's: the
  /// place, the league points and the record.
  String? _duelsStandingsText(GroupDto group) {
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

  /// The tabs of the league on screen (NKfrc01), for every system.
  Widget _viewPills(String k, List<String> tabs, int shown) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs,
    ),
    child: SegmentedPills(
      keyPrefix: '$k.view',
      labels: tabs,
      selectedIndex: shown,
      onSelected: (int selected) => setState(() => _view = selected),
    ),
  );

  /// The one page of a duels league (NKfrc01): the tabs and the view on
  /// screen as one scroll, so a short screen reaches the day and the
  /// standings by scrolling instead of squeezing them out.
  List<Widget> _duelsPage(GroupDto group, String k, {required int view}) {
    final FriendDuelListDto? rooms = ref
        .watch(friendDuelsProvider(group.id))
        .value;
    final List<String> tabs = <String>[
      'الترتيب',
      groupDuelsTitle,
      if (rooms != null) friendDuelsTitle,
    ];
    int shown = view;
    if (shown >= tabs.length) shown = tabs.length - 1;
    return <Widget>[
      // The tabs stay where they are on every view; today's opponent sits
      // under them, on the standings only: the day's own tab says who the
      // opponent is, and the rooms have no use for it.
      if (tabs.length > 1) _viewPills(k, tabs, shown),
      if (shown == 0)
        GroupDuelTodayCard(
          groupId: group.id,
          day: RiyadhDayTurnover.dayKeyOf(widget.now?.call() ?? DateTime.now()),
          myUserId: widget.myUserId,
          keyPrefix: '$k.today',
        ),
      if (shown == 0)
        _standingsTab(group, k, embedded: true)
      else if (shown == 1)
        _dayTab(group, k)
      else
        FriendDuelsList(
          groupId: group.id,
          keyPrefix: k,
          // Inside the page's own scroll: no height of its own.
          embedded: true,
          onOpen: (FriendDuelDto duel) => unawaited(
            _openRooms(
              group,
              FriendDuelScreen(groupId: group.id, duelId: duel.id),
            ),
          ),
          onCreate: () => unawaited(
            _openRooms(group, CreateFriendDuelScreen(groupId: group.id)),
          ),
        ),
      // NKfr01d: the last row clears the bottom bar.
      SizedBox(height: AppSpacing.md + MediaQuery.paddingOf(context).bottom),
    ];
  }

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
            // NKfrc01: the rooms are a tab once read, and never while the
            // read is refused or still on its way.
            final FriendDuelListDto? rooms = ref
                .watch(friendDuelsProvider(group.id))
                .value;
            final bool duels = group.system == duelsGroupSystem;
            final List<String> tabs = <String>[
              'الترتيب',
              if (duels) groupDuelsTitle,
              if (rooms != null) friendDuelsTitle,
            ];
            int view = _view;
            if (view >= tabs.length) view = tabs.length - 1;
            // NKwag02d: the share button's text; null while nothing shows.
            final String? standingsText = _standingsText(group);
            final GroupSystemOption? option = groupSystemOption(group.system);
            final String membersLine = _membersLabel(group.memberCount);
            // A duels league that already has its six members is running:
            // "starts from 6 members" no longer says anything to it.
            final String? hint = option == null
                ? null
                : option.token == duelsGroupSystem && group.memberCount >= 6
                ? 'كل يوم تلاقي عضواً والأكثر نقاطاً يفوز.'
                : option.hint;
            final String subtitle = option == null
                ? membersLine
                : option.token == duelsGroupSystem && group.memberCount >= 6
                ? '$membersLine · ${option.label}'
                : '$membersLine · ${option.label}: $hint';
            final List<Widget> header = <Widget>[
              // NKfrc01: the invitations waiting for an answer come first.
              GroupInvitationsCards(keyPrefix: k),
              // NKfr01b: the leagues, and a new one pinned beside them so it is
              // never lost at the end of the scroll. The selected one is blue,
              // like every other selection on this tab.
              Row(
                children: <Widget>[
                  Expanded(
                    child: SingleChildScrollView(
                      key: Key('$k.groups.scroll'),
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsetsDirectional.only(
                        start: AppSpacing.md,
                      ),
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
                                showCheckmark: false,
                                selectedColor: tokens.primary,
                                labelStyle: TextStyle(
                                  fontWeight: e.group.id == group.id
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: e.group.id == group.id
                                      ? tokens.onPrimary
                                      : tokens.textSecondary,
                                ),
                                onSelected: (_) => setState(() {
                                  _groupId = e.group.id;
                                  _week = null;
                                  _day = null;
                                  _view = 0;
                                }),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.xs,
                      end: AppSpacing.md,
                    ),
                    child: ActionChip(
                      key: Key('$k.create'),
                      avatar: const Icon(Icons.add_rounded),
                      label: const Text('شلة جديدة'),
                      onPressed: () =>
                          unawaited(_open(const CreateGroupScreen())),
                    ),
                  ),
                ],
              ),
              // NKfrc01: the league's card: its name, its members and how
              // it competes, and what a member does with it. The buttons
              // wrap, so a narrow screen with large text stacks them
              // instead of overflowing.
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: AppRadius.brCard,
                    border: Border.all(color: tokens.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // The name and the members' page on one line: the card
                      // stays short, so the board below it is what the eye
                      // meets first.
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              group.name,
                              key: Key('$k.name'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleMedium?.copyWith(
                                color: tokens.textPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          // Members, and leaving or deleting the league
                          // (audit M-26, batch 141). Default density: a
                          // compact button is a 40 dp target, under the 48 dp
                          // the audit holds every tap target to.
                          TextButton(
                            key: Key('$k.members'),
                            onPressed: () => unawaited(
                              _open(
                                GroupMembersScreen(
                                  group: group,
                                  isOwner: entry.role == 'owner',
                                ),
                              ),
                            ),
                            child: const Text('الأعضاء'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        key: Key('$k.subtitle'),
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      // NKscr03b: the two actions share one row, so the standings
                      // rise; at large text or on a narrow card each takes its
                      // own full row.
                      LayoutBuilder(
                        builder: (BuildContext context, BoxConstraints box) {
                          final bool oneRow =
                              standingsText != null &&
                              box.maxWidth >= 280 &&
                              MediaQuery.textScalerOf(context).scale(10) <= 13;
                          final double width = oneRow
                              ? (box.maxWidth - AppSpacing.sm) / 2
                              : box.maxWidth;
                          return Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: <Widget>[
                              SizedBox(
                                width: width,
                                child: FilledButton.icon(
                                  key: Key('$k.invite'),
                                  onPressed: () => unawaited(_invite(group)),
                                  icon: const Icon(
                                    Icons.person_add_alt_1_rounded,
                                  ),
                                  label: const Text('ادعُ صديقاً'),
                                ),
                              ),
                              if (standingsText != null)
                                SizedBox(
                                  width: width,
                                  child: OutlinedButton.icon(
                                    key: Key('$k.share'),
                                    onPressed: () => unawaited(
                                      _shareStandings(standingsText),
                                    ),
                                    icon: const Icon(Icons.ios_share_rounded),
                                    label: const Text('شارك في واتساب'),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ];
            // NKpg01b: every league scrolls as one page: the header, the
            // tabs and the viewer's line go up with the finger, and the
            // board takes the whole screen once they are gone.
            if (duels) {
              return ListView(
                key: Key('$k.duelsGroup.scroll'),
                // NKsqd10j2: a duels league scrolls as one page, so
                // its boards are never squeezed out by the rows
                // above them.
                children: <Widget>[
                  // Invitations, the leagues row and the league's card on
                  // top, the same place for every system; then the page.
                  header[0],
                  header[1],
                  header[2],
                  ..._duelsPage(group, k, view: view),
                ],
              );
            }
            final bool roomsView = view != 0 && rooms != null;
            final Widget? myStatus = roomsView
                ? null
                : _myStatusCard(group, k, onlyUnranked: true);
            return NestedScrollView(
              key: Key('$k.page.scroll'),
              headerSliverBuilder:
                  (BuildContext context, bool innerBoxIsScrolled) => <Widget>[
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          ...header,
                          if (tabs.length > 1) _viewPills(k, tabs, view),
                          if (myStatus != null) myStatus,
                        ],
                      ),
                    ),
                  ],
              body: roomsView
                  ? FriendDuelsList(
                      groupId: group.id,
                      keyPrefix: k,
                      onOpen: (FriendDuelDto duel) => unawaited(
                        _openRooms(
                          group,
                          FriendDuelScreen(groupId: group.id, duelId: duel.id),
                        ),
                      ),
                      onCreate: () => unawaited(
                        _openRooms(
                          group,
                          CreateFriendDuelScreen(groupId: group.id),
                        ),
                      ),
                    )
                  : _standingsTab(group, k, embedded: false, showStatus: false),
            );
          },
        );
  }
}

/// The viewer's line of the rows on screen (NKfrc01): their place among
/// the ranked rows, their points, and the gap to the place above -- or the
/// design's words for the leader and for a viewer not ranked. Null while
/// the viewer cannot be told from the rows at all.
({String headline, String? detail})? _statusOf({
  required List<_StatusRow> rows,
  String? byId,
  String? byName,
  String Function(int points) pointsLabel = _pointsLabel,
  bool brief = false,
}) {
  if (byId == null && byName == null) return null;
  int index = -1;
  if (byId != null) {
    for (int i = 0; i < rows.length; i++) {
      if (rows[i].id == byId) {
        index = i;
        break;
      }
    }
  }
  if (index == -1 && byName != null) {
    for (int i = 0; i < rows.length; i++) {
      if (rows[i].name == byName) {
        index = i;
        break;
      }
    }
  }
  if (index == -1) {
    return (headline: _notRankedLine, detail: null);
  }
  final _StatusRow mine = rows[index];
  if (mine.rank == 1) {
    return (
      headline: brief
          ? 'أنت المتصدّر'
          : 'أنت المتصدّر · ${pointsLabel(mine.points)}',
      detail: null,
    );
  }
  final String headline = brief
      ? 'مركزك ${mine.rank} من ${rows.length}'
      : 'مركزك ${mine.rank} من ${rows.length} · ${pointsLabel(mine.points)}';
  if (brief || index == 0) return (headline: headline, detail: null);
  final _StatusRow above = rows[index - 1];
  if (above.points == mine.points) {
    return (headline: headline, detail: 'متساوٍ في النقاط مع من قبلك');
  }
  return (
    headline: headline,
    detail:
        'الفارق عن المركز ${above.rank}: ${pointsLabel(above.points - mine.points)}',
  );
}

/// What the viewer's line says while they are not among the ranked rows.
const String _notRankedLine = 'لم تدخل الترتيب بعد. تظهر بعد أول نقاط لك.';

/// One row of the board on screen, as the viewer's own line reads it.
final class _StatusRow {
  const _StatusRow({
    required this.id,
    required this.name,
    required this.rank,
    required this.points,
  });

  final String id;
  final String? name;
  final int rank;
  final int points;
}

/// The viewer's participant id in [seasonId], taken from their own
/// prediction there -- the same source the boards' own rows are found by.
String? _myParticipantIdIn(
  List<FixturePredictionDto> predictions,
  String seasonId,
) {
  for (final FixturePredictionDto prediction in predictions) {
    if (prediction.seasonId == seasonId) return prediction.participantId;
  }
  return null;
}

/// Points in Arabic words (NKfrc01): `نقطة`, `نقطتان`, `3 نقاط`, `11 نقطة`.
String _pointsLabel(int points) {
  if (points == 1) return 'نقطة';
  if (points == 2) return 'نقطتان';
  if (points <= 10) return '$points نقاط';
  return '$points نقطة';
}

/// Members in Arabic words (NKfrc01): `عضو واحد`, `عضوان`, `4 أعضاء`,
/// `11 عضواً`.
String _membersLabel(int members) {
  if (members == 1) return 'عضو واحد';
  if (members == 2) return 'عضوان';
  if (members <= 10) return '$members أعضاء';
  return '$members عضواً';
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

/// Before any league (NKfrc01): the invitations waiting for an answer,
/// what a league is, the three steps, the ways to rank, and the two ways
/// in -- the design's fourth screen.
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
    final String k = keyPrefix;
    return ListView(
      key: Key('$k.start'),
      padding: const EdgeInsets.all(AppSpacing.md),
      children: <Widget>[
        // NKfrc01: a pending invitation comes first, for everyone.
        GroupInvitationsCards(keyPrefix: k),
        Text(
          'شلتك: ترتيب خاص بك وبأصدقائك',
          style: text.titleLarge?.copyWith(
            color: tokens.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // NKwag04b: for whoever runs a predictions group in WhatsApp.
        Container(
          key: Key('$k.start.whatsapp'),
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
                'التطبيق يحسب النقاط والترتيب بدل الفرز اليدوي.',
                style: text.bodyMedium?.copyWith(color: tokens.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                key: Key('$k.start.whatsapp.create'),
                onPressed: onCreate,
                child: const Text('أنشئ شلة لجروبك'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          key: Key('$k.start.steps'),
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
                'ثلاث خطوات',
                style: text.titleMedium?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '1. أنشئ شلة واختر طريقة الترتيب\n'
                '2. أرسل رابط الدعوة لأصدقائك\n'
                '3. تابعوا الترتيب وشاركوه في الجروب',
                style: text.bodyMedium?.copyWith(color: tokens.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'طرق الترتيب',
          style: text.titleMedium?.copyWith(
            color: tokens.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final GroupSystemOption option in groupSystemOptions)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Container(
              key: Key('$k.start.system.${option.token}'),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: AppRadius.brCard,
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    option.label,
                    style: text.titleSmall?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    option.hint,
                    style: text.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: Key('$k.start.create'),
          onPressed: onCreate,
          child: const Text('أنشئ شلة'),
        ),
        const SizedBox(height: AppSpacing.xs),
        OutlinedButton(
          key: Key('$k.start.join'),
          onPressed: onJoin,
          child: const Text('عندي رمز شلة'),
        ),
      ],
    );
  }
}
