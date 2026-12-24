library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../admin_providers.dart';
import '../../widgets/admin_ui_kit.dart';

// NKadm05ba_06
/// One match's predictions, before or after scoring, opened from the match's
/// sheet (adm05ba). Reads `GET /admin/fixtures/{id}/predictions`.
class AdminFixturePredictionsView extends ConsumerStatefulWidget {
  const AdminFixturePredictionsView({
    super.key,
    required this.fixtureId,
    required this.title,
  });

  final String fixtureId;

  /// The match, as its row names it.
  final String title;

  @override
  ConsumerState<AdminFixturePredictionsView> createState() =>
      _AdminFixturePredictionsViewState();
}

class _AdminFixturePredictionsViewState
    extends ConsumerState<AdminFixturePredictionsView> {
  @override
  void initState() {
    super.initState();
    // A provider is not changed while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  void _load() => ref
      .read(adminFixturePredictionsControllerProvider.notifier)
      .load(widget.fixtureId);

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<FixturePredictionDto>>? state = ref.watch(
      adminFixturePredictionsControllerProvider,
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        AdminSectionHeader(title: widget.title),
        switch (state) {
          AsyncData<List<FixturePredictionDto>>(:final value)
              when value.isEmpty =>
            AdminCard(
              child: AdminEmptyState(
                icon: Icons.rule_folder_rounded,
                title: l10n.adminPredictionsEmpty,
              ),
            ),
          AsyncData<List<FixturePredictionDto>>(:final value) => Column(
            children: <Widget>[
              for (final FixturePredictionDto prediction in value) ...<Widget>[
                _PredictionRowCard(prediction: prediction),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ),
          AsyncError<List<FixturePredictionDto>>(:final error) =>
            AdminFailureCard(
              title: 'تعذّر تحميل التوقعات',
              error: error,
              onRetry: _load,
              retryKey: const Key('admin.predictions.retry'),
            ),
          _ => const AdminSkeletonRows(),
        },
      ],
    );
  }
}

/// Fallback when the server joined no display name: a short slice of the
/// id instead of a full UUID filling the row.
String _shortId(String participantId) => participantId.length <= 8
    ? participantId
    : '${participantId.substring(0, 8)}…';

class _PredictionRowCard extends StatelessWidget {
  const _PredictionRowCard({required this.prediction});

  final FixturePredictionDto prediction;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens t = context.tokens;
    return AdminCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  prediction.displayName.isNotEmpty
                      ? prediction.displayName
                      : _shortId(prediction.participantId),
                  key: Key('admin.predictions.item.${prediction.id}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyLarge?.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.adminPredictionSubmittedAtLabel(prediction.submittedAt),
                  style: context.text.labelSmall?.copyWith(
                    color: t.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (prediction.isDouble) ...[
            Icon(Icons.star_rounded, size: 16, color: t.gold),
            const SizedBox(width: AppSpacing.xs),
          ],
          Text(
            '${prediction.homeGoals}-${prediction.awayGoals}',
            key: Key('admin.predictions.score.${prediction.id}'),
            style: context.text.titleMedium?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
