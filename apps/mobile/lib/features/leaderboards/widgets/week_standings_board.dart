// NK419c_01
/// The Week tab's two pieces (script 419c): the board of one week, and the bar
/// that walks from week to week.
///
/// A week is named by its Monday, `YYYY-MM-DD`, in Riyadh time (see
/// `WeekKeys`). The server owns every rule about weeks -- who ranks, which
/// week has started -- so the board only shows what `GET /weeks/{week}`
/// returned, and the bar only offers the Mondays its parent allows: nothing
/// before [WeekNavigator.firstWeek] and nothing after
/// [WeekNavigator.currentWeek] (a week that has not started is refused by the
/// server, so it is never asked for).
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../competition/widgets/async_list_view.dart';
import '../../groups/league_invite.dart';
import '../champions_providers.dart';
import '../leaderboards_providers.dart';
import '../week_champions_providers.dart';
import '../week_keys.dart';
import 'leaderboard_board.dart';

/// Renders [weekBoardProvider] for one week as a [LeaderboardBoard].
///
/// The board is keyed by user: the viewer's row is found by [myUserId]. A
/// week nobody has scored in yet is a legitimate empty board, never an error;
/// a week the server refuses shows the usual error with a retry.
class WeekStandingsBoard extends ConsumerWidget {
  /// Creates the board of [week].
  const WeekStandingsBoard({
    required this.week,
    required this.keyPrefix,
    this.myUserId,
    this.myDisplayName,
    this.showHeader = false,
    this.header,
    this.groupId,
    super.key,
  });

  /// The week's Monday (`YYYY-MM-DD`).
  final String week;

  /// The key namespace for the rendered rows.
  final String keyPrefix;

  /// The signed-in user's id.
  final String? myUserId;

  /// Fallback for finding the viewer's row.
  final String? myDisplayName;

  /// Whether the viewer summary leads the list.
  final bool showHeader;

  /// Shown above the standings (the week champion's celebration), and above
  /// the empty message of a week nobody has scored in.
  final Widget? header;

  /// The friends' league whose members the board is narrowed to, or null
  /// for the board of everyone (`GET /groups/{id}/week-board/{week}`).
  final String? groupId;

  /// Drops the board shown so the next build reads it again.
  void _reload(WidgetRef ref) {
    final String? group = groupId;
    if (group == null) {
      ref.invalidate(weekBoardProvider(week));
    } else {
      ref.invalidate(groupWeekBoardProvider((groupId: group, week: week)));
    }
  }

  Future<WeekBoardDto> _load(WidgetRef ref) {
    final String? group = groupId;
    return group == null
        ? ref.read(weekBoardProvider(week).future)
        : ref.read(groupWeekBoardProvider((groupId: group, week: week)).future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? group = groupId;
    final AsyncValue<WeekBoardDto> standings = group == null
        ? ref.watch(weekBoardProvider(week))
        : ref.watch(groupWeekBoardProvider((groupId: group, week: week)));
    // A friends' board is the friends' own: no crown of the weeks' champions.
    final Set<String> champions = group == null
        ? ref.watch(championUserIdsProvider)
        : const <String>{};
    return AsyncListView<WeekBoardEntryDto>(
      value: standings.whenData((board) => board.entries),
      emptyMessage: l10n.leaderboardWeekEmpty,
      header: header,
      onRetry: () => _reload(ref),
      onRefresh: () async {
        _reload(ref);
        if (group == null) ref.invalidate(weekChampionsProvider);
        try {
          await _load(ref);
        } on Object {
          // A failed reload shows its error through the board itself.
        }
      },
      listBuilder: (context, entries) => LeaderboardBoard(
        keyPrefix: keyPrefix,
        myParticipantId: myUserId,
        myDisplayName: myDisplayName,
        showHeader: showHeader,
        header: header,
        entries: <BoardEntry>[
          for (final WeekBoardEntryDto e in entries)
            BoardEntry(
              participantId: e.userId,
              rank: e.rank,
              displayName: e.displayName,
              points: e.points,
              pointsLabel: l10n.pointsAbbreviated(e.points),
              subtitle: l10n.leaderboardEntriesCounted(e.fixturesScored),
              matchesCount: e.fixturesScored,
              // Same rule as the monthly board: exact scorelines over decided
              // fixtures, and no label at all before anything is decided.
              accuracyPercent: e.decidedCount <= 0
                  ? null
                  : (e.exactCount * 100 / e.decidedCount).round(),
              champion: champions.contains(e.userId),
            ),
        ],
      ),
    );
  }
}

/// The bar above the week's board: the week's Monday-to-Sunday range between
/// a previous and a next button, and a way back to the current week.
///
/// It decides nothing about which weeks exist. [firstWeek] and [currentWeek]
/// are Monday keys the parent chooses; the buttons stop there, and every move
/// is reported through [onSelected] with the Monday key to show next.
class WeekNavigator extends StatelessWidget {
  /// Creates the bar for [week].
  const WeekNavigator({
    required this.week,
    required this.currentWeek,
    required this.firstWeek,
    required this.onSelected,
    this.keyPrefix = 'leaderboards.week',
    super.key,
  });

  /// The week shown, a Monday key.
  final String week;

  /// The week of now, a Monday key: the last one that can be shown.
  final String currentWeek;

  /// The earliest week that can be shown, a Monday key.
  final String firstWeek;

  /// Called with the Monday key the player moved to.
  final ValueChanged<String> onSelected;

  /// The key namespace: `.previous`, `.next`, `.label` and `.current`.
  final String keyPrefix;

  /// The week before [week], or null at [firstWeek] (or for a bad key).
  String? get _previous {
    final String? key = WeekKeys.shifted(week, -1);
    if (key == null || key.compareTo(firstWeek) < 0) return null;
    return key;
  }

  /// The week after [week], or null at [currentWeek] (or for a bad key).
  String? get _next {
    final String? key = WeekKeys.shifted(week, 1);
    if (key == null || key.compareTo(currentWeek) > 0) return null;
    return key;
  }

  /// «30 November – 6 December»: the Monday and the Sunday that ends it.
  String _rangeLabel(BuildContext context) =>
      WeekKeys.rangeLabel(week, Localizations.localeOf(context).toString());

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String? previous = _previous;
    final String? next = _next;
    final bool isCurrent = week == currentWeek;
    return Material(
      color: tokens.surface,
      borderRadius: AppRadius.brLg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Row(
          children: <Widget>[
            // `chevron_left` turns with the reading direction, so in Arabic
            // the first button points right: back in time, as the text runs.
            IconButton(
              key: Key('$keyPrefix.previous'),
              tooltip: l10n.leaderboardWeekPrevious,
              color: tokens.textPrimary,
              disabledColor: tokens.textMuted.withValues(alpha: 0.5),
              onPressed: previous == null ? null : () => onSelected(previous),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // One line at any text size: the range shrinks to fit
                  // instead of wrapping and pushing the board down (419d).
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _rangeLabel(context),
                      key: Key('$keyPrefix.label'),
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!isCurrent)
                    TextButton(
                      key: Key('$keyPrefix.current'),
                      onPressed: () => onSelected(currentWeek),
                      style: TextButton.styleFrom(
                        foregroundColor: tokens.primaryText,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(l10n.leaderboardWeekThis, maxLines: 1),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: Key('$keyPrefix.next'),
              tooltip: l10n.leaderboardWeekNext,
              color: tokens.textPrimary,
              disabledColor: tokens.textMuted.withValues(alpha: 0.5),
              onPressed: next == null ? null : () => onSelected(next),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}
