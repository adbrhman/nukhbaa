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

  Widget _fill({required Widget child}) =>
      embedded ? child : Expanded(child: child);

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
            skipLoadingOnRefresh: false,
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
                          child: _DuelCard(keyPrefix: k, duel: duel),
                        ),
                    ],
                  )
                : AsyncListView<GroupDuelDayPairDto>(
                    key: Key('$k.list'),
                    value: dayRead.whenData(
                      (GroupDuelDayDto? d) => d?.duels ?? const [],
                    ),
                    emptyMessage: groupDuelDayNone,
                    onRetry: () => ref.invalidate(groupDuelDayProvider(key)),
                    itemBuilder: (context, duel) =>
                        _DuelCard(keyPrefix: k, duel: duel),
                  ),
          ),
        ),
      ],
    );
  }
}

/// One duel of the day: both names, the points each scored and who won.
class _DuelCard extends StatelessWidget {
  const _DuelCard({required this.keyPrefix, required this.duel});

  final String keyPrefix;
  final GroupDuelDayPairDto duel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String k = keyPrefix;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Material(
        color: tokens.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.brCard,
          side: BorderSide(color: tokens.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      duel.firstName ?? duel.first,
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
                      '${duel.firstPoints} - ${duel.secondPoints}',
                      key: Key('$k.duel.${duel.first}.points'),
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      duel.secondName ?? duel.second,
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
              const SizedBox(height: AppSpacing.xs),
              Text(
                groupDuelOutcomeLabel(duel),
                key: Key('$k.duel.${duel.first}.result'),
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
