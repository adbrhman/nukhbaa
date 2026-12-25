/// The day board of a `duels` group (sqd08e): the duels of one written
/// day, exactly as the server settled them, and the day bar that walks the
/// days the league tab allows.
///
/// The server owns every rule: who sees the day, which day was settled and
/// what its points were. A day not written yet is a day of its own, shown
/// in words, never an error.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/error/error_presenter.dart';
import '../../competition/widgets/async_list_view.dart';
import '../group_duel_providers.dart';
import '../group_duel_texts.dart';
import 'day_navigator.dart';

/// The day's key, `YYYY-MM-DD` of the local date [day] names.
String _keyOf(DateTime day) {
  final String year = day.year.toString().padLeft(4, '0');
  final String month = day.month.toString().padLeft(2, '0');
  final String date = day.day.toString().padLeft(2, '0');
  return '$year-$month-$date';
}

/// The duels of one day of [groupId], between the day bar above and the
/// day's own board.
class GroupDuelDayBoard extends ConsumerWidget {
  /// Creates the board of [day].
  const GroupDuelDayBoard({
    required this.groupId,
    required this.day,
    required this.firstDay,
    required this.lastDay,
    required this.onSelected,
    required this.keyPrefix,
    this.embedded = false, // NKsqd10j4
    this.myUserId, // NKsqd10n8
    this.showMine = true,
    super.key,
  });

  /// The group whose duels are shown.
  final String groupId;

  /// The day shown, a day key.
  final DateTime day;

  /// The earliest day that can be shown, a day key.
  final DateTime firstDay;

  /// The last day that can be shown, a day key.
  final DateTime lastDay;

  /// Called with the day the player moved to.
  final ValueChanged<DateTime> onSelected;

  /// The widget-test key namespace.
  final String keyPrefix;

  // NKsqd10j5
  /// True inside a parent that scrolls: the board takes its own height.
  final bool embedded;

  /// NKsqd10n9: the signed-in user, to name their opponent of today.
  final String? myUserId;

  /// False when the parent already names today's opponent.
  final bool showMine;

  Widget _fill({required Widget child}) =>
      embedded ? child : Expanded(child: child);

  // NKsqd10p2
  /// Whether the signed-in member plays [duel]: their own row is marked, so
  /// it is found at a glance among the day's duels.
  bool _isMine(GroupDuelDayPairDto duel) =>
      myUserId != null && (duel.first == myUserId || duel.second == myUserId);

  /// Today before it is decided: my opponent first, then every duel.
  Widget _upcomingDay(BuildContext context, GroupDuelDayDto value) {
    final AppTokens tokens = context.tokens;
    String? mine;
    String note = _liveNote(0, 0); // NKsqd10q6
    final bool anyScored = value.duels.any(
      (GroupDuelDayPairDto d) => d.firstPoints > 0 || d.secondPoints > 0,
    );
    for (final GroupDuelDayPairDto duel in value.duels) {
      if (duel.first == myUserId) {
        mine = 'خصمك اليوم: ${groupDuelMemberName(duel.secondName)}';
        note = _liveNote(duel.firstPoints, duel.secondPoints);
      } else if (duel.second == myUserId) {
        mine = 'خصمك اليوم: ${groupDuelMemberName(duel.firstName)}';
        note = _liveNote(duel.secondPoints, duel.firstPoints);
      }
    }
    if (myUserId != null && value.resting == myUserId) {
      mine = 'أنت في راحة اليوم.';
    }
    final Widget column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showMine)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (mine != null)
                  Text(
                    mine,
                    key: Key('$keyPrefix.mine'),
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                Text(
                  note,
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        for (final GroupDuelDayPairDto duel in value.duels)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: _DuelCard(
              keyPrefix: keyPrefix,
              duel: duel,
              upcoming: true,
              live: anyScored,
              mine: _isMine(duel),
            ),
          ),
      ],
    );
    return embedded ? column : SingleChildScrollView(child: column);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String k = keyPrefix;
    final String dayKey = _keyOf(day);
    final GroupDuelDayKey key = (groupId: groupId, day: dayKey);
    final AsyncValue<GroupDuelDayDto?> dayRead = ref.watch(
      groupDuelDayProvider(key),
    );
    return Column(
      // NKsqd10j6
      mainAxisSize: embedded ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: DayNavigator(
            day: day,
            firstDay: firstDay,
            lastDay: lastDay,
            keyPrefix: '$k.day',
            onSelected: onSelected,
          ),
        ),
        // NKsqd10j7
        _fill(
          child: dayRead.when(
            // NKsqd10r1: the 45 s re-read of an undecided day keeps the
            // cards on screen instead of swapping them for a spinner.
            skipLoadingOnRefresh: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: TextButton(
                key: Key('$k.retry'),
                onPressed: () => ref.invalidate(groupDuelDayProvider(key)),
                child: Text(
                  groupDuelErrorMessage(ErrorPresenter.asAppError(error)),
                ),
              ),
            ),
            data: (GroupDuelDayDto? value) => value == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        groupDuelDayNone,
                        key: Key('$k.empty'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.tokens.textSecondary),
                      ),
                    ),
                  )
                // NKsqd10p1
                : value.isUpcoming
                ? _upcomingDay(context, value)
                : value.isCancelled
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        groupDuelDayCancelled,
                        key: Key('$k.cancelled'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.tokens.textSecondary),
                      ),
                    ),
                  )
                // NKsqd10j8
                : embedded
                ? Column(
                    key: Key('$k.list'),
                    children: <Widget>[
                      for (final GroupDuelDayPairDto duel in value.duels)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: _DuelCard(
                            keyPrefix: k,
                            duel: duel,
                            mine: _isMine(duel),
                          ),
                        ),
                    ],
                  )
                : AsyncListView<GroupDuelDayPairDto>(
                    key: Key('$k.list'),
                    spaced: true,
                    value: dayRead.whenData(
                      (GroupDuelDayDto? d) => d?.duels ?? const [],
                    ),
                    emptyMessage: groupDuelDayNone,
                    onRetry: () => ref.invalidate(groupDuelDayProvider(key)),
                    itemBuilder: (context, duel) => _DuelCard(
                      keyPrefix: k,
                      duel: duel,
                      mine: _isMine(duel),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// One duel of the day: both names, the points each scored and who won.
class _DuelCard extends StatelessWidget {
  const _DuelCard({
    required this.keyPrefix,
    required this.duel,
    this.upcoming = false, // NKsqd10p3
    this.live = false,
    this.mine = false,
  });

  /// True for the signed-in member's own duel.
  final bool mine;

  final bool upcoming;

  /// True once a match of the day is settled: a level duel reads 0 - 0.
  final bool live;

  final String keyPrefix;
  final GroupDuelDayPairDto duel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String k = keyPrefix;
    // NKsqd10r2: one sentence for a screen reader instead of three pieces.
    // NKsqd10r5
    final String who1 = groupDuelMemberName(duel.firstName);
    final String who2 = groupDuelMemberName(duel.secondName);
    final String spoken = upcoming && !live
        ? '$who1 ضد $who2، لم تُسجَّل نقاط بعد'
        : '$who1 ضد $who2، النتيجة ${duel.firstPoints} مقابل ${duel.secondPoints}';
    final Widget card = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Material(
        color: tokens.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.brCard,
          side: BorderSide(
            color: mine ? tokens.primaryText : tokens.border,
            width: mine ? 2 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (mine)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Text(
                    'مواجهتك',
                    key: Key('$k.duel.${duel.first}.mine'),
                    style: context.text.labelMedium?.copyWith(
                      color: tokens.primaryText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      groupDuelMemberName(duel.firstName),
                      key: Key('$k.duel.${duel.first}.name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    child: Text(
                      // NKsqd10p4
                      upcoming && !live
                          ? 'ضد'
                          : '${duel.firstPoints} - ${duel.secondPoints}',
                      key: Key('$k.duel.${duel.first}.points'),
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      groupDuelMemberName(duel.secondName),
                      key: Key('$k.duel.${duel.first}.second'),
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              // NKsqd10p5
              if (!upcoming) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  groupDuelOutcomeLabel(duel),
                  key: Key('$k.duel.${duel.first}.result'),
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      child: card,
    );
  }
}

// NKsqd10q7
/// The line under today's opponent: the live score once a match is settled,
/// the waiting line before that.
String _liveNote(int mine, int theirs) => mine > 0 || theirs > 0
    ? 'الآن: نقاطك $mine ونقاط خصمك $theirs. تُحسم بعد آخر مباراة.'
    : 'تُحسب النتيجة بعد انتهاء مباريات اليوم.';
