/// The celebration of a crowned month at the top of the leaderboard.
///
/// Drawn in the order the design fixed, back to front:
///
/// 1. [ChampionBackdrop] -- the champion's picture, faint, behind the whole
///    header, fading out before the board begins;
/// 2. the celebration -- gold light and ribbons, the crown, and a light
///    shower of confetti that falls once and stops;
/// 3. the champion's picture in a gold frame inside a laurel wreath
///    ([ChampionFramedPhoto]), the place "1" under it;
/// 4. "بطل شهر سبتمبر 2026", the name, the points and the accuracy, the
///    congratulations and the prize.
///
/// The ranking follows underneath, untouched: the screen stays a
/// leaderboard, not a poster. The hero keeps the brand's own navy and gold
/// whatever theme the viewer runs -- it is the same picture the champion
/// shares ([ChampionShareCard]). The admin's preview draws these same
/// widgets, with the picture still on the device ([previewPhotos]).
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/web_links.dart';
import '../../../core/design/app_motion.dart';
import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/app_motion_widgets.dart';
import '../../../core/ui/avatar_bytes_provider.dart';
import '../../../core/ui/share_picture.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/sign_in_screen.dart' show kBrandLogoAsset;
import '../champions_providers.dart';
import '../cup_champions_providers.dart';
import 'champion_crown.dart';

part 'champion_spotlight_frames.dart';
part 'champion_spotlight_painters.dart';
part 'champion_spotlight_share.dart';

// The hero is a picture that can leave the app (the champion shares it), so
// it keeps the brand's own colours whatever theme the viewer runs: the dark
// palette, read from AppColors rather than copied (UI-33).
const Color _navy = AppColors.background;
const Color _navyRaised = AppColors.surface;
const Color _gold = AppColors.gold;
const Color _goldDeep = AppColors.goldDark;
const Color _white = AppColors.textPrimary;
const Color _muted = AppColors.textMuted;

const List<String> _monthsAr = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

const List<String> _monthsEn = <String>[
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// A stored month label (`09/2026`) by name in [locale]'s language:
/// `سبتمبر 2026`, or `سبتمبر` without the year. A label in another shape is
/// returned as it is.
String championMonthName(String label, Locale locale, {bool withYear = true}) {
  final List<String> parts = label.split('/');
  if (parts.length != 2) return label;
  final int? month = int.tryParse(parts.first);
  final int? year = int.tryParse(parts.last);
  if (month == null || year == null || month < 1 || month > 12) return label;
  final String name = (locale.languageCode == 'ar'
      ? _monthsAr
      : _monthsEn)[month - 1];
  return withYear ? '$name $year' : name;
}

/// The picture to draw for [champion]: the one the admin is previewing, else
/// the celebration picture, else the champion's own profile picture. Null
/// while it loads, when there is none, or when it failed -- the frame then
/// shows the name's first letter.
Uint8List? championPhotoBytes(
  WidgetRef ref,
  MonthChampionDto champion, [
  Map<String, Uint8List> previewPhotos = const <String, Uint8List>{},
]) {
  final Uint8List? local = previewPhotos[champion.userId];
  if (local != null) return local;
  final String? path = champion.photoUrl ?? champion.avatarUrl;
  if (path == null) return null;
  return ref.watch(avatarBytesProvider(path)).value;
}

/// The title over a crowning: `بطل شهر سبتمبر 2026`, or its two-champion
/// form.
String championTitle(
  AppLocalizations l10n,
  List<MonthChampionDto> champions, [
  Locale locale = const Locale('ar'),
]) {
  final String month = champions.isEmpty
      ? ''
      : championMonthName(champions.first.seasonLabel, locale);
  return champions.length > 1
      ? l10n.championTitleTwo(month)
      : l10n.championTitleOne(month);
}

/// The title over a hero: the double's own when [isDouble] (the month's
/// champion also won that month's Elite Cup), else [championTitle].
String championHeroTitle(
  AppLocalizations l10n,
  List<MonthChampionDto> champions,
  Locale locale, {
  required bool isDouble,
}) => isDouble
    ? l10n.championDoubleTitle(
        championMonthName(champions.first.seasonLabel, locale),
      )
    : championTitle(l10n, champions, locale);

/// Layer 1: the champion's picture, faint, behind the leaderboard's header.
///
/// Decoration only: it takes no touch and says nothing to a screen reader.
/// Without any picture it is the gold light alone.
class ChampionBackdrop extends ConsumerWidget {
  /// Creates the backdrop for [champions] (one or two, of one month).
  const ChampionBackdrop({
    required this.champions,
    this.previewPhotos = const <String, Uint8List>{},
    super.key,
  });

  /// The celebrated champions.
  final List<MonthChampionDto> champions;

  /// Pictures still on the admin's device, by user id.
  final Map<String, Uint8List> previewPhotos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Uint8List? bytes;
    for (final MonthChampionDto c in champions) {
      bytes ??= championPhotoBytes(ref, c, previewPhotos);
    }
    final Uint8List? photo = bytes;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.35),
                  radius: 0.9,
                  colors: <Color>[
                    _gold.withValues(alpha: 0.22),
                    _gold.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
            if (photo != null)
              ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (Rect rect) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[_white, Colors.transparent],
                  stops: <double>[0.3, 1],
                ).createShader(rect),
                child: Image.memory(
                  photo,
                  key: const Key('champion.backdrop.photo'),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  opacity: const AlwaysStoppedAnimation<double>(0.16),
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Layers 2 to 4: the hero of the leaderboard while a crowning is being
/// celebrated -- the design of 2026-09-29, one hero per champion.
///
/// It can fold into a one-line strip, for a small screen or a player who has
/// seen it; the confetti falls once when it first appears and never loops.
/// The champion sees "شارك تتويجك" under their own hero ([viewerUserId]).
class ChampionSpotlight extends ConsumerStatefulWidget {
  /// Creates the spotlight for [champions] (one or two, of one month).
  const ChampionSpotlight({
    required this.champions,
    required this.keyPrefix,
    this.previewPhotos = const <String, Uint8List>{},
    this.onOpenRecord,
    this.viewerUserId,
    this.margin = const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    super.key,
  });

  /// The celebrated champions.
  final List<MonthChampionDto> champions;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// Pictures still on the admin's device, by user id.
  final Map<String, Uint8List> previewPhotos;

  /// Opens the champions' record; null hides the link (the admin preview).
  final VoidCallback? onOpenRecord;

  /// The signed-in player: a champion sees the share button on their hero.
  final String? viewerUserId;

  /// Space around the hero.
  final EdgeInsetsGeometry margin;

  @override
  ConsumerState<ChampionSpotlight> createState() => _ChampionSpotlightState();
}

class _ChampionSpotlightState extends ConsumerState<ChampionSpotlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _confetti = AnimationController(
    vsync: this,
    duration: AppMotion.celebration,
  );
  bool? _expanded;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A short screen starts folded, so the board keeps most of the room.
    _expanded ??= MediaQuery.sizeOf(context).height >= 600;
    if (!_started) {
      _started = true;
      if (!MediaQuery.disableAnimationsOf(context)) {
        _confetti.forward();
      }
    }
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _share(MonthChampionDto champion) {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => ChampionShareDialog(
          champion: champion,
          previewPhotos: widget.previewPhotos,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Locale locale = Localizations.localeOf(context);
    final List<MonthChampionDto> champions = widget.champions;
    final bool expanded = _expanded ?? true;
    // The Elite Cup's titles, to name a champion who won both of a month.
    final List<CupChampionDto> cup =
        ref.watch(cupChampionsProvider).value?.champions ??
        const <CupChampionDto>[];
    final String title = championHeroTitle(
      l10n,
      champions,
      locale,
      isDouble: champions.length == 1 && isCupDouble(champions.single, cup),
    );
    final String p = widget.keyPrefix;
    // The second and third places of the same month (0191), once the admin
    // fixed them; nothing before.
    final List<MonthPodiumDto> podium = champions.isEmpty
        ? const <MonthPodiumDto>[]
        : (ref
                  .watch(monthChampionsProvider)
                  .value
                  ?.podiumOf(champions.first.seasonId) ??
              const <MonthPodiumDto>[]);

    final Widget controls = Row(
      children: <Widget>[
        if (!expanded) ...<Widget>[
          const ChampionCrown(size: 22),
          const SizedBox(width: AppSpacing.xs),
        ],
        Expanded(
          child: expanded
              ? const SizedBox.shrink()
              : Text(
                  '$title: ${champions.map((c) => c.displayName).join(l10n.boardListSeparator)}',
                  key: Key('$p.title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: _gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
        if (widget.onOpenRecord != null)
          TextButton(
            key: Key('$p.record'),
            onPressed: widget.onOpenRecord,
            style: TextButton.styleFrom(
              foregroundColor: _muted,
              // Standard density: compact drew 40 dp (script 272).
            ),
            child: Text(l10n.championsRecordTitle),
          ),
        IconButton(
          key: Key('$p.toggle'),
          tooltip: expanded
              ? l10n.championSpotlightCollapse
              : l10n.championSpotlightExpand,
          // 48 dp, not compact's 40 x 40 (Accessibility Scanner, script
          // 272: the fold button on the admin preview).
          color: _muted,
          icon: Icon(
            expanded
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
          ),
          onPressed: () => setState(() => _expanded = !expanded),
        ),
      ],
    );

    return Container(
      key: Key('$p.spotlight'),
      margin: widget.margin,
      decoration: BoxDecoration(
        borderRadius: AppRadius.brLg,
        border: Border.all(color: _gold.withValues(alpha: 0.5)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_navyRaised, _navy],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          // Layer 2: the gold light and ribbons, then the confetti.
          const Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: CustomPaint(painter: _RibbonsPainter()),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _confetti,
                  builder: (context, _) => CustomPaint(
                    painter: _ConfettiPainter(
                      progress: _confetti.value,
                      running: _confetti.isAnimating,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.xs,
              AppSpacing.xs,
            ),
            child: AppFoldSize(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  controls,
                  if (expanded)
                    for (final MonthChampionDto c in champions)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: AppSpacing.sm,
                          bottom: AppSpacing.md,
                        ),
                        child: ChampionHeroBody(
                          champion: c,
                          title: isCupDouble(c, cup)
                              ? championHeroTitle(
                                  l10n,
                                  <MonthChampionDto>[c],
                                  locale,
                                  isDouble: true,
                                )
                              : title,
                          isDouble: isCupDouble(c, cup),
                          keyPrefix: p,
                          titleKeyed: c == champions.first,
                          bytes: championPhotoBytes(
                            ref,
                            c,
                            widget.previewPhotos,
                          ),
                          onShare: c.userId == widget.viewerUserId
                              ? () => _share(c)
                              : null,
                        ),
                      ),
                  if (expanded && podium.isNotEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpacing.sm,
                        bottom: AppSpacing.md,
                      ),
                      child: ChampionPodiumRow(
                        podium: podium,
                        keyPrefix: p,
                        previewPhotos: widget.previewPhotos,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One champion's hero: the words on the reading side, the picture in its
/// wreath on the other -- the layout of the design.
class ChampionHeroBody extends StatelessWidget {
  /// Creates the hero of [champion].
  const ChampionHeroBody({
    required this.champion,
    required this.title,
    required this.keyPrefix,
    required this.bytes,
    this.titleKeyed = true,
    this.isDouble = false,
    this.onShare,
    super.key,
  });

  /// The champion.
  final MonthChampionDto champion;

  /// `بطل شهر سبتمبر 2026`.
  final String title;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// The picture, or null for the first letter.
  final Uint8List? bytes;

  /// Whether the title carries the `.title` key (the first hero only).
  final bool titleKeyed;

  /// Whether the champion also won that month's Elite Cup.
  final bool isDouble;

  /// Shares the crowning; null hides the button.
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final Locale locale = Localizations.localeOf(context);
    final int? accuracy = champion.accuracyPercent;
    final String id = champion.userId;
    final String month = championMonthName(
      champion.seasonLabel,
      locale,
      withYear: false,
    );

    final Widget words = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: const BoxDecoration(
            borderRadius: AppRadius.brXl,
            gradient: LinearGradient(colors: <Color>[_gold, _goldDeep]),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const ChampionCrown(size: 16, light: _navyRaised, dark: _navy),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  title,
                  key: titleKeyed ? Key('$keyPrefix.title') : null,
                  maxLines: isDouble ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelLarge?.copyWith(
                    color: _navy,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          champion.displayName,
          key: Key('$keyPrefix.name.$id'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: context.text.titleLarge?.copyWith(
            color: _white,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        IntrinsicHeight(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              _Stat(
                label: l10n.boardColPoints,
                value: '${champion.points}',
                valueKey: Key('$keyPrefix.points.$id'),
                color: _white,
              ),
              if (accuracy != null) ...<Widget>[
                VerticalDivider(
                  color: _muted.withValues(alpha: 0.4),
                  width: AppSpacing.xl,
                ),
                _Stat(
                  label: l10n.boardColAccuracy,
                  value: '$accuracy%',
                  valueKey: Key('$keyPrefix.accuracy.$id'),
                  color: _gold,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const ChampionCrown(size: 14),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                l10n.championCongrats,
                style: context.text.titleSmall?.copyWith(
                  color: _gold,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            const ChampionCrown(size: 14),
          ],
        ),
        Text(
          isDouble ? l10n.championDoubleLine : l10n.championCongratsLine(month),
          key: Key('$keyPrefix.line.$id'),
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: _white,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (onShare != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          FilledButton.icon(
            key: Key('$keyPrefix.share.$id'),
            onPressed: onShare,
            style: FilledButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: _navy,
              // Standard density: a 48 dp target (script 272).
            ),
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(l10n.championShareButton),
          ),
        ],
      ],
    );

    return Semantics(
      container: true,
      label: <String>[
        title,
        if (isDouble) l10n.championDoubleLine,
        champion.displayName,
        l10n.boardPoints(champion.points),
        if (accuracy != null) l10n.boardAccuracyIs(accuracy),
      ].join(l10n.boardListSeparator),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double photo = (constraints.maxWidth * 0.3).clamp(84.0, 150.0);
          return Row(
            children: <Widget>[
              Expanded(child: ExcludeSemantics(child: words)),
              const SizedBox(width: AppSpacing.xs),
              ExcludeSemantics(
                child: _Medallion(
                  key: Key('$keyPrefix.photo.$id'),
                  displayName: champion.displayName,
                  bytes: bytes,
                  size: photo,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.valueKey,
    required this.color,
  });

  final String label;
  final String value;
  final Key valueKey;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label, style: context.text.labelMedium?.copyWith(color: _muted)),
        Text(
          value,
          key: valueKey,
          textDirection: TextDirection.ltr,
          style: context.text.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}
