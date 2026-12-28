// NKrdm06a
/// Share the month (plan R05a): a picture card of the viewer's own accuracy
/// this month -- the percent, right of decided, the exact scores and the
/// longest right run -- with the site's link in the text.
///
/// Every number is the server's, from `GET /me/insights`. The card carries
/// no prediction, no other player and not the community's percent.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';

import '../../core/config/web_links.dart';
import '../../core/design/app_radius.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/share_picture.dart';
import '../../l10n/app_localizations.dart';
import '../auth/sign_in_screen.dart' show kBrandLogoAsset;
import 'insights_screen.dart' show percentText;

// The card leaves the app as a picture, so it keeps the brand's dark colours
// whatever theme the viewer runs, as the hit card does (UI-33).
const Color _navy = AppColors.background;
const Color _navyRaised = AppColors.surface;
const Color _blue = AppColors.primaryLight;
const Color _gold = AppColors.gold;
const Color _white = AppColors.textPrimary;
const Color _muted = AppColors.textMuted;

/// Opens the preview of the card. [share] replaces the phone's sheet in a
/// test.
Future<void> showInsightsShare(
  BuildContext context,
  InsightsDto insights, {
  ShareSheet? share,
}) => showDialog<void>(
  context: context,
  builder: (_) => InsightsShareDialog(insights: insights, share: share),
);

/// The preview of the card, with the share and close actions.
class InsightsShareDialog extends StatefulWidget {
  /// Creates the dialog for [insights].
  const InsightsShareDialog({required this.insights, this.share, super.key});

  /// What the card shows.
  final InsightsDto insights;

  /// The share sheet; the phone's when null.
  final ShareSheet? share;

  @override
  State<InsightsShareDialog> createState() => _InsightsShareDialogState();
}

class _InsightsShareDialogState extends State<InsightsShareDialog> {
  final GlobalKey _cardKey = GlobalKey();
  bool _sharing = false;
  bool _shareFailed = false;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            RepaintBoundary(
              key: _cardKey,
              child: InsightsShareCard(insights: widget.insights),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('insightsShare.share'),
                    onPressed: _sharing ? null : () => unawaited(_share()),
                    icon: const Icon(Icons.ios_share_rounded),
                    label: Text(l10n.shareHitShareButton),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                TextButton(
                  key: const Key('insightsShare.close'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.shareHitCloseButton),
                ),
              ],
            ),
            // A share that could not open says so (audit L-18).
            if (_shareFailed) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                sharePictureFailedText,
                key: const Key('insightsShare.failed'),
                textAlign: TextAlign.center,
                style: TextStyle(color: context.tokens.errorText),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _share() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() {
      _sharing = true;
      _shareFailed = false;
    });
    try {
      final String message = l10n.shareAccuracyMessage(
        widget.insights.month.percent ?? 0,
      );
      final bool shared = await sharePicture(
        boundaryKey: _cardKey,
        text: '$message\n${l10n.shareHitJoin(appSiteLink())}',
        fileName: 'nukhba-accuracy.png',
        share: widget.share,
      );
      if (mounted && !shared) setState(() => _shareFailed = true);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}

/// The picture itself.
class InsightsShareCard extends StatelessWidget {
  /// Creates the card for [insights].
  const InsightsShareCard({required this.insights, super.key});

  /// What the card shows.
  final InsightsDto insights;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    const TextStyle white = TextStyle(color: _white);
    return Container(
      key: const Key('insightsShare.card'),
      width: 320,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: const BoxDecoration(
        color: _navy,
        borderRadius: AppRadius.brCardLarge,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: AppRadius.brMd,
                child: Image.asset(
                  kBrandLogoAsset,
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.appTitle,
                      style: white.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: AppFontSize.s18,
                      ),
                    ),
                    Text(
                      l10n.tagline,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: AppFontSize.s11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            l10n.shareAccuracyTitle,
            textAlign: TextAlign.center,
            style: white.copyWith(
              fontWeight: FontWeight.w800,
              fontSize: AppFontSize.s18,
            ),
          ),
          Text(
            percentText(insights.month.percent),
            key: const Key('insightsShare.percent'),
            style: const TextStyle(
              color: _gold,
              fontWeight: FontWeight.w800,
              fontSize: AppFontSize.s24 * 2,
            ),
          ),
          Text(
            l10n.shareAccuracyLine(
              insights.month.correct,
              insights.month.decided,
            ),
            key: const Key('insightsShare.line'),
            textAlign: TextAlign.center,
            style: white.copyWith(fontSize: AppFontSize.s15),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _StatBox(
                  label: l10n.shareAccuracyExactLabel,
                  value: insights.month.exact,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _StatBox(
                  label: l10n.shareAccuracyRunLabel,
                  value: insights.longestCorrectRun,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One number and what it counts, read as one.
class _StatBox extends StatelessWidget {
  const _StatBox({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: _navyRaised,
          borderRadius: AppRadius.brMd,
          border: Border.all(color: _blue),
        ),
        child: Column(
          children: <Widget>[
            Text(
              '$value',
              style: const TextStyle(
                color: _white,
                fontWeight: FontWeight.w800,
                fontSize: AppFontSize.s22,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: AppFontSize.s11),
            ),
          ],
        ),
      ),
    );
  }
}
