// NK420c2_01
/// The celebration of a crowned week (script 420c2), for the top of the week
/// tab: the champion in a gold frame, the name, the points and the accuracy,
/// the congratulations with the week's range, and the second and third place
/// under it.
///
/// It is its own widget and leaves `champion_spotlight.dart` untouched: that
/// one is written for a month (`MonthChampionDto`, a month's name, a prize,
/// a share button). The server owns who is crowned and until when the
/// celebration runs (`celebrate_until`, see `celebratingWeekChampion`); this
/// only draws the row it is given. The hero keeps the brand's own navy and
/// gold whatever theme the viewer runs, like the month's. It can fold into a
/// one-line strip. Nothing here ranks, counts or decides anything.
library;

import 'dart:typed_data';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/design/app_typography.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/ui/avatar_bytes_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../week_keys.dart';
import 'champion_crown.dart';
import 'champion_spotlight.dart' show ChampionFramedPhoto;

const Color _navy = AppColors.background;
const Color _navyRaised = AppColors.surface;
const Color _gold = AppColors.gold;
const Color _goldDeep = AppColors.goldDark;
const Color _white = AppColors.textPrimary;
const Color _muted = AppColors.textMuted;
const Color _silver = Color(0xFFC9D1DC);
const Color _silverDeep = Color(0xFF8E99A8);
const Color _bronze = Color(0xFFD9955B);
const Color _bronzeDeep = Color(0xFF9A5B2E);

/// The hero of the week that was just crowned, with its podium.
class WeekChampionSpotlight extends ConsumerStatefulWidget {
  /// Creates the celebration of [champion]; [podium] holds the second and
  /// third place of the same week (`WeekChampionsDto.podiumOf`), empty until
  /// they are fixed.
  const WeekChampionSpotlight({
    required this.champion,
    required this.keyPrefix,
    this.podium = const <WeekPodiumDto>[],
    this.margin = const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    super.key,
  });

  /// The celebrated champion.
  final WeekChampionDto champion;

  /// The second and third place of the champion's week.
  final List<WeekPodiumDto> podium;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// Space around the hero.
  final EdgeInsetsGeometry margin;

  @override
  ConsumerState<WeekChampionSpotlight> createState() =>
      _WeekChampionSpotlightState();
}

class _WeekChampionSpotlightState extends ConsumerState<WeekChampionSpotlight> {
  bool? _expanded;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A short screen starts folded, so the board keeps most of the room.
    _expanded ??= MediaQuery.sizeOf(context).height >= 600;
  }

  Uint8List? _bytes(String? path) =>
      path == null ? null : ref.watch(avatarBytesProvider(path)).value;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String locale = Localizations.localeOf(context).toString();
    final WeekChampionDto c = widget.champion;
    final String p = widget.keyPrefix;
    final bool expanded = _expanded ?? true;
    final String title = l10n.weekChampionTitle;
    final String range = WeekKeys.rangeLabel(c.week, locale);
    final int? accuracy = c.accuracyPercent;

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
                  '$title: ${c.displayName}',
                  key: Key('$p.strip'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall?.copyWith(
                    color: _gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
        IconButton(
          key: Key('$p.toggle'),
          tooltip: expanded
              ? l10n.championSpotlightCollapse
              : l10n.championSpotlightExpand,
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
                  key: Key('$p.title'),
                  maxLines: 1,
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
          c.displayName,
          key: Key('$p.name'),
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
        // A Wrap, not a Row: the two figures sit side by side when the column
        // is wide enough and fold onto two lines when it is not (a 360px
        // phone at text x2), instead of running off the edge.
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xl,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            _Stat(
              label: l10n.boardColPoints,
              value: '${c.points}',
              valueKey: Key('$p.points'),
              color: _white,
            ),
            if (accuracy != null)
              _Stat(
                label: l10n.boardColAccuracy,
                value: '$accuracy%',
                valueKey: Key('$p.accuracy'),
                color: _gold,
              ),
          ],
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
          l10n.weekChampionCongratsLine(range),
          key: Key('$p.range'),
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: _white,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );

    final Widget hero = Semantics(
      container: true,
      label: <String>[
        title,
        c.displayName,
        l10n.boardPoints(c.points),
        if (accuracy != null) l10n.boardAccuracyIs(accuracy),
        range,
      ].join(l10n.boardListSeparator),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double photo = (constraints.maxWidth * 0.3).clamp(84.0, 150.0);
          return Row(
            children: <Widget>[
              Expanded(child: ExcludeSemantics(child: words)),
              const SizedBox(width: AppSpacing.xs),
              ExcludeSemantics(
                child: ChampionFramedPhoto(
                  key: Key('$p.photo'),
                  displayName: c.displayName,
                  bytes: _bytes(c.photoUrl ?? c.avatarUrl),
                  size: photo,
                ),
              ),
            ],
          );
        },
      ),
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.xs,
          AppSpacing.xs,
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              controls,
              if (expanded)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: AppSpacing.sm,
                    bottom: AppSpacing.md,
                  ),
                  child: hero,
                ),
              if (expanded && widget.podium.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    end: AppSpacing.sm,
                    bottom: AppSpacing.md,
                  ),
                  child: _WeekPodiumRow(podium: widget.podium, keyPrefix: p),
                ),
            ],
          ),
        ),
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
        Text(
          value,
          key: valueKey,
          style: context.text.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w900,
          ),
        ),
        Text(label, style: context.text.labelSmall?.copyWith(color: _muted)),
      ],
    );
  }
}

/// The second and third place of the week: a round picture in a silver or
/// bronze frame with its place on it, the name, the points and the accuracy.
/// Words come from the l10n keys the boards already use, so the row reads in
/// either language; the place itself is only a numeral on the medal.
class _WeekPodiumRow extends ConsumerWidget {
  const _WeekPodiumRow({required this.podium, required this.keyPrefix});

  final List<WeekPodiumDto> podium;
  final String keyPrefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Row(
      key: Key('$keyPrefix.podium'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final WeekPodiumDto place in podium)
          Expanded(child: _place(context, ref, l10n, place)),
      ],
    );
  }

  Widget _place(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    WeekPodiumDto place,
  ) {
    final bool second = place.place == 2;
    final Color light = second ? _silver : _bronze;
    final Color deep = second ? _silverDeep : _bronzeDeep;
    final String? path = place.photoUrl ?? place.avatarUrl;
    final Uint8List? bytes = path == null
        ? null
        : ref.watch(avatarBytesProvider(path)).value;
    final String trimmed = place.displayName.trim();
    final int? accuracy = place.accuracyPercent;
    const double size = 56;
    return Column(
      key: Key('$keyPrefix.podium.${place.place}'),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: size,
          height: size + 12,
          child: Stack(
            alignment: Alignment.topCenter,
            children: <Widget>[
              Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[light, deep, light],
                  ),
                ),
                child: ClipOval(
                  child: bytes == null
                      ? Container(
                          color: _navyRaised,
                          alignment: Alignment.center,
                          child: Text(
                            trimmed.isEmpty
                                ? '?'
                                : trimmed.substring(0, 1).toUpperCase(),
                            style: TextStyle(
                              color: light,
                              fontWeight: FontWeight.w800,
                              fontSize: size * 0.36,
                            ),
                          ),
                        )
                      : Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) =>
                              Container(color: _navyRaised),
                        ),
                ),
              ),
              Positioned(
                bottom: 0,
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: light,
                    border: Border.all(color: _navy, width: 2),
                  ),
                  child: Text(
                    '${place.place}',
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.w900,
                      fontSize: AppFontSize.s12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          place.displayName,
          key: Key('$keyPrefix.podium.${place.place}.name'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(
            color: _white,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          l10n.boardPoints(place.points),
          key: Key('$keyPrefix.podium.${place.place}.points'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: context.text.labelSmall?.copyWith(color: light),
        ),
        if (accuracy != null)
          Text(
            l10n.boardAccuracyIs(accuracy),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: context.text.labelSmall?.copyWith(color: _muted),
          ),
      ],
    );
  }
}
