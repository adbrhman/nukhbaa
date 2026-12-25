/// The bar above a friends' league's day board (sqd07): the day's date
/// between a previous and a next button, and a way back to the latest day.
/// It decides nothing about which days exist: [DayNavigator.firstDay] and
/// [DayNavigator.lastDay] are the parent's.
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';

/// The day bar. Every day is a day key: a local date at midnight.
class DayNavigator extends StatelessWidget {
  /// Creates the bar for [day].
  const DayNavigator({
    required this.day,
    required this.firstDay,
    required this.lastDay,
    required this.onSelected,
    required this.keyPrefix,
    super.key,
  });

  /// The day shown.
  final DateTime day;

  /// The earliest day that can be shown.
  final DateTime firstDay;

  /// The last day that can be shown.
  final DateTime lastDay;

  /// Called with the day the player moved to.
  final ValueChanged<DateTime> onSelected;

  /// The key namespace: `.previous`, `.next`, `.label` and `.latest`.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // The calendar's own arithmetic, so no clock change skips a day.
    final DateTime? previous = day.isAfter(firstDay)
        ? DateTime(day.year, day.month, day.day - 1)
        : null;
    final DateTime? next = day.isBefore(lastDay)
        ? DateTime(day.year, day.month, day.day + 1)
        : null;
    final String label = intl.DateFormat(
      'EEEE d MMMM yyyy',
      Localizations.localeOf(context).toString(),
    ).format(day);
    return Material(
      color: tokens.surface,
      borderRadius: AppRadius.brLg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Row(
          children: <Widget>[
            IconButton(
              key: Key('$keyPrefix.previous'),
              tooltip: 'اليوم السابق',
              color: tokens.textPrimary,
              disabledColor: tokens.textMuted.withValues(alpha: 0.5),
              onPressed: previous == null ? null : () => onSelected(previous),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // One line at any text size.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      key: Key('$keyPrefix.label'),
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  // The row keeps its height on the latest day, so the list
                  // under the bar does not jump when a day is walked back;
                  // a league with a single day has nothing to walk to.
                  // NKscr03b: on the latest day the reserved line says so in quiet words
                  // instead of leaving a blank hole under the date.
                  if (firstDay != lastDay)
                    SizedBox(
                      height: 40,
                      child: day == lastDay
                          ? Center(
                              child: Text(
                                'أحدث يوم',
                                key: Key('$keyPrefix.latestNote'),
                                maxLines: 1,
                                style: context.text.labelSmall?.copyWith(
                                  color: tokens.textMuted,
                                ),
                              ),
                            )
                          : TextButton(
                              key: Key('$keyPrefix.latest'),
                              onPressed: () => onSelected(lastDay),
                              style: TextButton.styleFrom(
                                foregroundColor: tokens.primaryText,
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('أحدث يوم', maxLines: 1),
                              ),
                            ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: Key('$keyPrefix.next'),
              tooltip: 'اليوم التالي',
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
