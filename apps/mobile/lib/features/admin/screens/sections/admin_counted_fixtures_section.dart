// ignore_for_file: unused_result
library;

import '../../../../core/design/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// NKadm05bb_06

import '../../../../core/design/app_spacing.dart';
// NKadm05bb_07
import '../../../../l10n/app_localizations.dart';
import '../../../fixture_prediction/current_month_fixtures_providers.dart';
import '../../admin_providers.dart';
import '../../widgets/admin_ui_kit.dart';

/// Admin read-only view of fixtures that already produced a non-empty
/// per-fixture score projection in the current month. It owns the scroll of
/// the results page, so what waits for a result scrolls above it (adm05bb).
class AdminCountedFixturesSection extends ConsumerWidget {
  const AdminCountedFixturesSection({
    super.key,
    this.leading = const <Widget>[],
  });

  // NKadm05bb_08
  /// Drawn above the counted matches, in the same scroll.
  final List<Widget> leading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(adminCountedFixturesProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(currentMonthFixturesProvider);
        try {
          await ref.refresh(adminCountedFixturesProvider.future);
        } on Object {
          // The failure card below says it.
        }
      },
      child: ListView(
        key: const PageStorageKey<String>('admin.scroll.results'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        children: <Widget>[
          ...leading,
          AdminSectionHeader(
            title: l10n.adminCountedFixturesTab,
            subtitle: l10n.adminCountedFixturesSubtitle,
          ),
          ...state.when(
            skipLoadingOnReload: true,
            loading: () => const <Widget>[AdminSkeletonRows()],
            error: (error, _) => <Widget>[
              AdminFailureCard(
                title: 'تعذّر تحميل المباريات المحتسبة',
                error: error,
                retrying: state.isLoading,
                retryKey: const Key('admin.results.counted.retry'),
                onRetry: () {
                  ref.invalidate(currentMonthFixturesProvider);
                  ref.invalidate(adminCountedFixturesProvider);
                },
              ),
            ],
            data: (fixtures) => <Widget>[
              if (fixtures.isEmpty)
                AdminEmptyState(
                  icon: Icons.fact_check_outlined,
                  title: l10n.adminCountedFixturesEmpty,
                ),
              for (final AdminCountedFixture counted in fixtures)
                Padding(
                  key: Key(
                    'admin.results.counted.${counted.item.fixture.fixtureId}',
                  ),
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _CountedCard(counted: counted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountedCard extends StatelessWidget {
  const _CountedCard({required this.counted});

  final AdminCountedFixture counted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final fixture = counted.item.fixture;
    final home = fixture.homeTeam ?? '—';
    final away = fixture.awayTeam ?? '—';
    final kickoff = _formatKickoff(fixture.kickoffAt);
    return AdminCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.tokens.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.check_circle_outline_rounded,
              color: context.tokens.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$home × $away',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: context.tokens.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${fixture.leagueName ?? counted.item.competitionName} • $kickoff',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: context.tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            l10n.adminCountedLabel,
            style: context.text.labelMedium?.copyWith(
              color: context.tokens.primaryText,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatKickoff(String? raw) {
  // NK299_10 Riyadh's clock (script 299).
  final date = raw == null
      ? null
      : DateTime.tryParse(raw)?.toUtc().add(const Duration(hours: 3));
  if (date == null) return '—';
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '${date.day}/${date.month} • $hour:$minute';
}
