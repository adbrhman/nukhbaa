// The picture the champion shares and its preview (imp05b), moved as
// they were.
part of 'champion_spotlight.dart';

/// The picture the champion shares: the same hero, fixed at a card's width,
/// with the brand's name under it.
class ChampionShareCard extends ConsumerWidget {
  /// Creates the card for [champion].
  const ChampionShareCard({
    required this.champion,
    this.previewPhotos = const <String, Uint8List>{},
    super.key,
  });

  /// The champion.
  final MonthChampionDto champion;

  /// Pictures still on the admin's device, by user id.
  final Map<String, Uint8List> previewPhotos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Locale locale = Localizations.localeOf(context);
    // The card wears the same title the hero does.
    final bool isDouble = isCupDouble(
      champion,
      ref.watch(cupChampionsProvider).value?.champions ??
          const <CupChampionDto>[],
    );
    return Container(
      key: const Key('championShare.card'),
      width: 340,
      decoration: const BoxDecoration(
        borderRadius: AppRadius.brCardLarge,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_navyRaised, _navy],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          const Positioned.fill(child: CustomPaint(painter: _RibbonsPainter())),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ChampionHeroBody(
                  champion: champion,
                  title: championHeroTitle(
                    l10n,
                    <MonthChampionDto>[champion],
                    locale,
                    isDouble: isDouble,
                  ),
                  isDouble: isDouble,
                  keyPrefix: 'championShare',
                  bytes: championPhotoBytes(ref, champion, previewPhotos),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    ClipRRect(
                      borderRadius: AppRadius.brSm,
                      child: Image.asset(
                        kBrandLogoAsset,
                        width: 28,
                        height: 28,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    // Flexible: the card is a fixed 340 wide, and a long
                    // tagline must shorten rather than overflow it.
                    Flexible(
                      child: Text(
                        '${l10n.appTitle} · ${l10n.tagline}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelMedium?.copyWith(
                          color: _muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The share preview: the card as it will be sent, share and close.
class ChampionShareDialog extends ConsumerStatefulWidget {
  /// Creates the dialog for [champion].
  const ChampionShareDialog({
    required this.champion,
    this.previewPhotos = const <String, Uint8List>{},
    super.key,
  });

  /// The champion sharing their crowning.
  final MonthChampionDto champion;

  /// Pictures still on the admin's device, by user id.
  final Map<String, Uint8List> previewPhotos;

  @override
  ConsumerState<ChampionShareDialog> createState() =>
      _ChampionShareDialogState();
}

class _ChampionShareDialogState extends ConsumerState<ChampionShareDialog> {
  final GlobalKey _cardKey = GlobalKey();
  bool _sharing = false;
  bool _shareFailed = false;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            FittedBox(
              child: RepaintBoundary(
                key: _cardKey,
                child: ChampionShareCard(
                  champion: widget.champion,
                  previewPhotos: widget.previewPhotos,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('championShare.share'),
                    onPressed: _sharing ? null : () => unawaited(_send()),
                    icon: const Icon(Icons.ios_share_rounded),
                    label: Text(l10n.shareHitShareButton),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                TextButton(
                  key: const Key('championShare.close'),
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
                key: const Key('championShare.failed'),
                textAlign: TextAlign.center,
                style: TextStyle(color: context.tokens.errorText),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _send() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Locale locale = Localizations.localeOf(context);
    setState(() {
      _sharing = true;
      _shareFailed = false;
    });
    try {
      final String month = championMonthName(
        widget.champion.seasonLabel,
        locale,
      );
      final bool isDouble = isCupDouble(
        widget.champion,
        ref.read(cupChampionsProvider).value?.champions ??
            const <CupChampionDto>[],
      );
      final String message = isDouble
          ? l10n.championDoubleShareMessage(month)
          : l10n.championShareMessage(month);
      final String text = '$message\n${l10n.shareHitJoin(appSiteLink())}';
      final bool shared = await sharePicture(
        boundaryKey: _cardKey,
        text: text,
        fileName: 'nukhba-champion.png',
      );
      if (mounted && !shared) setState(() => _shareFailed = true);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
