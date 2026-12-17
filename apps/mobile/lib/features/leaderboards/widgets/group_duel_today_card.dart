/// Today's duel of the signed-in member, above the league's views: who the
/// opponent is and, once decided, how it ended. Says nothing while loading,
/// on a failure, or for a member outside the cycle.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../group_duel_providers.dart';
import '../group_duel_texts.dart';

/// The card of [day] for [myUserId] in [groupId].
class GroupDuelTodayCard extends ConsumerWidget {
  /// Creates the card.
  const GroupDuelTodayCard({
    required this.groupId,
    required this.day,
    required this.keyPrefix,
    this.myUserId,
    super.key,
  });

  /// The league.
  final String groupId;

  /// Today, a day key.
  final DateTime day;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// The signed-in user.
  final String? myUserId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String dayKey =
        '${day.year}-${'${day.month}'.padLeft(2, '0')}-'
        '${'${day.day}'.padLeft(2, '0')}';
    final GroupDuelDayDto? value = ref
        .watch(groupDuelDayProvider((groupId: groupId, day: dayKey)))
        .value;
    final String? me = myUserId;
    if (value == null || value.isCancelled || me == null) {
      return const SizedBox.shrink();
    }
    String? opponent;
    String note = 'تُحسب النتيجة بعد انتهاء مباريات اليوم.';
    for (final GroupDuelDayPairDto duel in value.duels) {
      final bool first = duel.first == me;
      if (!first && duel.second != me) continue;
      // NKsqd10r6
      opponent = groupDuelMemberName(first ? duel.secondName : duel.firstName);
      final int mine = first ? duel.firstPoints : duel.secondPoints;
      final int theirs = first ? duel.secondPoints : duel.firstPoints;
      if (!value.isUpcoming) {
        final String outcome = mine > theirs
            ? 'فزت'
            : mine < theirs
            ? 'خسرت'
            : 'تعادلت';
        note = '$outcome: نقاطك $mine ونقاط خصمك $theirs';
      } else if (mine > 0 || theirs > 0) {
        // NKsqd10q5
        note = 'الآن: نقاطك $mine ونقاط خصمك $theirs. تُحسم بعد آخر مباراة.';
      }
    }
    final bool resting = value.resting == me;
    if (opponent == null && !resting) return const SizedBox.shrink();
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
            if (!resting)
              Text(
                'خصمك اليوم',
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            Text(
              resting ? 'أنت في راحة اليوم' : opponent!,
              key: Key('$keyPrefix.opponent'),
              textAlign: TextAlign.center,
              style: context.text.titleLarge?.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (!resting)
              Text(
                note,
                key: Key('$keyPrefix.note'),
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
