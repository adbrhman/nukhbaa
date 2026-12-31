import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/design/app_radius.dart';
import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../core/error/error_presenter.dart';
import '../../core/format/timestamps.dart';
import '../../core/time/riyadh_day_turnover.dart';
import '../../core/ui/app_button.dart';
import '../../core/ui/brand_mark.dart';
import '../../core/ui/forward_chevron.dart';
import '../../core/ui/score_pill.dart';
import '../../core/ui/team_logo.dart';
import '../../core/ui/unread_badge.dart';
import '../../l10n/app_localizations.dart';
import '../competition/competition_providers.dart';
import '../competition/team_catalog_index.dart';
import '../competition/team_identity.dart';
import '../fixture_prediction/current_month_fixtures_providers.dart';
import '../fixture_prediction/widgets/live_home_card.dart';
import '../fixture_prediction/widgets/live_matches_chip.dart';
import '../leaderboards/leaderboards_providers.dart';
import '../history/prediction_history_providers.dart';
import '../history/prediction_history_screen.dart';
import '../notifications/notifications_providers.dart';
import '../notifications/notifications_screen.dart';
import '../notifications/web_push_card.dart';
import '../update/update_gate.dart';
import 'pending_predictions_provider.dart';

part 'home_screen_highlights.dart';
part 'home_screen_overview.dart';
part 'home_screen_pending.dart';

/// The real authenticated home surface. It is intentionally a read-only
/// summary: fixtures and active seasons come from server-backed providers,
/// while detailed prediction and leaderboard flows remain in their own tabs.
/// The daily-challenge card is not part of this screen's information flow.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.user,
    required this.onOpenMatches,
    required this.onOpenAccount,
    this.onOpenLeaders,
    super.key,
  });

  final AuthenticatedUserDto user;
  final VoidCallback onOpenMatches;
  final VoidCallback onOpenAccount;

  /// Opens the leaderboard tab from the month card (script 161); without
  /// it the card opens the matches instead.
  final VoidCallback? onOpenLeaders;

  /// How many of the day's matches the home page lists.
  static const int highlightCount = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final fixtures = ref.watch(currentMonthFixturesProvider);
    final seasons = ref.watch(activeSeasonsProvider);
    final name = user.displayName.trim().isEmpty ? 'المتنبئ' : user.displayName;
    final _Highlights highlights = _Highlights.from(
      fixtures.value ?? const <CurrentMonthFixtureItemDto>[],
    );
    final _MonthStanding? standing = _MonthStanding.read(
      ref,
      seasons: seasons.value,
      fixtures: fixtures.value,
    );

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(currentMonthFixturesProvider);
            ref.invalidate(activeSeasonsProvider);
            // Refresh the prediction summary used by the home feed.
            ref.invalidate(myFixturePredictionsProvider);
            try {
              await ref.read(currentMonthFixturesProvider.future);
            } on Object {
              // The provider keeps the error visible in the page; a pull to
              // refresh should still finish its gesture normally.
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
            children: <Widget>[
              _HomeHeader(onAccount: onOpenAccount),
              const SizedBox(height: 20),
              Text(
                'مرحبًا، $name',
                key: const Key('home.welcome'),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'تابع مبارياتك وأثبت أنك من النخبة.',
                style: TextStyle(color: tokens.textSecondary),
              ),
              const SizedBox(height: 16),
              // A newer build waiting, when the update check says so.
              const _UpdateNudgeCard(),
              // Flow: pending action, live match, fixtures, monthly overview, history.
              MergeSemantics(
                child: _PendingPredictionsCard(
                  pending: ref.watch(pendingPredictionsProvider),
                  onPredict: onOpenMatches,
                ),
              ),
              // While a match the player predicted is in play: what it
              // would earn and their month place if it ended now; hidden
              // otherwise.
              LiveHomeCard(onOpenMatches: onOpenMatches),
              if (highlights.items.isNotEmpty) ...<Widget>[
                const SizedBox(height: 24),
                _SectionHeader(
                  title: highlights.isToday
                      ? 'أهم مباريات اليوم'
                      : 'أقرب المباريات القادمة',
                  action: 'عرض الكل',
                  onAction: onOpenMatches,
                ),
                const SizedBox(height: 10),
                for (final CurrentMonthFixtureItemDto item
                    in highlights.items) ...<Widget>[
                  MergeSemantics(
                    child: _HighlightRow(item: item, onTap: onOpenMatches),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
              const SizedBox(height: 24),
              MergeSemantics(
                child: _OverviewCard(
                  fixtures: fixtures,
                  standing: standing,
                  onOpenMatches: onOpenMatches,
                  onOpenLeaders: onOpenLeaders ?? onOpenMatches,
                  onRetry: () {
                    ref.invalidate(currentMonthFixturesProvider);
                    ref.invalidate(activeSeasonsProvider);
                  },
                ),
              ),
              const SizedBox(height: 18),
              // "My predictions" left the bottom bar for the head-to-head
              // league (2026-10-10); it opens from here.
              const MergeSemantics(child: _MyPredictionsCard()),
              const SizedBox(height: 18),
              // Web notification setup stays secondary to football activity.
              const WebPushCard(),
            ],
          ),
        ),
      ),
    );
  }
}

/// A newer build is waiting (batch 147): an Android build a week old with
/// a release out, or a web page left open across a release. One tap
/// updates; the cross closes the card until the app starts again.
class _UpdateNudgeCard extends ConsumerWidget {
  const _UpdateNudgeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(updateNudgeProvider)) return const SizedBox.shrink();
    final LatestBuildDto? pending = ref.watch(pendingUpdateProvider);
    if (!kIsWeb && pending == null) return const SizedBox.shrink();
    final tokens = context.tokens;

    void update() {
      if (kIsWeb) {
        ref.read(pageReloaderProvider)();
        return;
      }
      final LatestBuildDto? release = pending;
      if (release != null) unawaited(installUpdate(context, ref, release));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Container(
        key: const Key('home.updateNudge'),
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.xs,
          AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: AppRadius.brLg,
          border: Border.all(color: tokens.primary),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.system_update_rounded, color: tokens.primaryText),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'نسخة أحدث من نُخبة جاهزة',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              key: const Key('home.updateNudge.update'),
              onPressed: update,
              child: const Text('حدِّث'),
            ),
            IconButton(
              key: const Key('home.updateNudge.close'),
              tooltip: 'إغلاق',
              onPressed: () => ref.read(updateNudgeProvider.notifier).close(),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the caller's predictions ("توقعاتي") as a page of its own, with
/// its back button: the tab it used to be went to the head-to-head league.
class _MyPredictionsCard extends StatelessWidget {
  const _MyPredictionsCard();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface,
      borderRadius: AppRadius.brLg,
      child: InkWell(
        key: const Key('home.myPredictions'),
        borderRadius: AppRadius.brLg,
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const PredictionHistoryScreen(),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: AppRadius.brLg,
            border: Border.all(color: tokens.border),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.bolt_rounded, color: tokens.primaryText),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'توقعاتي',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: AppFontSize.s15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'كل توقعاتك ونتائجها في مكان واحد',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: AppFontSize.s12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ForwardChevron(color: tokens.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
