library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/format/timestamps.dart';
import '../../fixture_prediction/current_month_fixtures_providers.dart';
import '../admin_providers.dart';
import '../screens/sections/admin_home_section.dart';
import 'admin_ui_kit.dart';

/// Why a match waits, in words; null when the server gave no reason.
String? _reasonText(String? reason) => switch (reason) {
  'overdue' => 'تأخّرت نتيجتها من المزوّد',
  'postponed' => 'المزوّد يقول: مؤجّلة',
  'cancelled' => 'المزوّد يقول: أُلغيت',
  'correctionUnsettled' => 'نتيجة المزوّد تخالف تصحيح المشرف',
  _ => null,
};

/// «بانتظار النتيجة» atop النتائج والاحتساب (2026-10-08): the month's real
/// matches that are over with no result -- the very list the home page and
/// the menu count ([fixturesAwaitingResult]) -- each filling the form below
/// with its league, month and match. Nothing shows when none waits.
class AdminAwaitingResults extends ConsumerWidget {
  const AdminAwaitingResults({
    super.key,
    required this.onPick,
    this.now,
    this.subtitle = 'اضغط مباراة لتعبئة النموذج بها',
  });

  // NKadm05bb_04
  /// What a tap on a match does, in words.
  final String subtitle;

  /// Called with the tapped match.
  final ValueChanged<CurrentMonthFixtureItemDto> onPick;

  /// The clock; null reads the real time.
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    // NK301_02 the players' own read of the month (script 301), shared
    // with the matches tab: the panel's dashboard read three more things
    // (the user count, the audit log, the competitions) to show this.
    final List<CurrentMonthFixtureItemDto> items = switch (ref.watch(
      currentMonthFixturesProvider,
    )) {
      AsyncData<List<CurrentMonthFixtureItemDto>>(:final value) =>
        fixturesAwaitingResult(value, (now ?? DateTime.now)()),
      _ => const <CurrentMonthFixtureItemDto>[],
    };
    if (items.isEmpty) return const SizedBox.shrink();
    // Read only when something waits.
    final Map<String, String> reasons = switch (ref.watch(
      adminResultExceptionsProvider,
    )) {
      AsyncData<Map<String, String>>(:final value) => value,
      _ => const <String, String>{},
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: AdminCard(
        key: const Key('admin.results.awaiting'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AdminSectionHeader(
              title: 'بانتظار النتيجة (${items.length})',
              // NKadm05bb_05
              subtitle: subtitle,
            ),
            for (final CurrentMonthFixtureItemDto item in items)
              // A ListTile paints its ink on the nearest Material; the card's
              // own background would hide it.
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  key: Key('admin.results.awaiting.${item.fixture.fixtureId}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.scoreboard_rounded, color: t.gold),
                  title: Text(
                    '${item.fixture.homeTeam ?? 'غير محدد'} × '
                    '${item.fixture.awayTeam ?? 'غير محدد'}',
                    style: context.text.bodyMedium?.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.fixture.kickoffAt == null
                            ? 'موعد غير محدد'
                            : formatTimestamp(context, item.fixture.kickoffAt!),
                        style: context.text.bodySmall?.copyWith(
                          color: t.textSecondary,
                        ),
                      ),
                      if (_reasonText(reasons[item.fixture.fixtureId])
                          case final String why)
                        Text(
                          why,
                          key: Key(
                            'admin.results.awaiting.reason.'
                            '${item.fixture.fixtureId}',
                          ),
                          style: context.text.bodySmall?.copyWith(
                            color: t.errorText,
                          ),
                        ),
                    ],
                  ),
                  onTap: () => onPick(item),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
