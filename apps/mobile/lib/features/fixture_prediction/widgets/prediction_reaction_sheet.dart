/// The sheet behind a cell of the predictions board (migration 0094): one
/// player's prediction, the reactions it received, and -- on someone
/// else's -- the six reactions to give, change, or take back by tapping the
/// chosen one again. A choice closes the sheet and shows on the board at
/// once, before the server answers. The owner hears of the first reaction
/// each player gives, in the inbox. Reactions carry no points.
///
/// Every kind is drawn as an icon with its name: emoji glyphs show as boxes
/// in the app's typeface. Each kind keeps its own colour, from the theme's
/// tokens so both themes keep their contrast; the viewer's own choice is the
/// blue frame and the blue name.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/screen_views.dart';
import '../../../core/design/app_sizes.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/design/app_typography.dart';
import '../../../core/format/timestamps.dart';
import '../../../l10n/app_localizations.dart';
import '../../moderation/blocked_players.dart';
import '../../moderation/player_menu_button.dart';
import '../fixture_prediction_providers.dart';
import '../prediction_reactions_providers.dart';
import 'day_hero_card.dart';

/// How each reaction kind looks: its icon and its name.
const Map<String, (IconData, String)> predictionReactionLooks =
    <String, (IconData, String)>{
      'like': (Icons.thumb_up_alt_rounded, 'أعجبني'),
      'fire': (Icons.local_fire_department_rounded, 'نار'),
      'clap': (Icons.celebration_rounded, 'تصفيق'),
      'laugh': (Icons.sentiment_very_satisfied_rounded, 'ضحك'),
      'sad': (Icons.sentiment_dissatisfied_rounded, 'حزين'),
      'shock': (Icons.priority_high_rounded, 'مفاجأة'),
    };

/// The colour of each reaction kind, wherever it is drawn.
Color predictionReactionColor(AppTokens tokens, String kind) => switch (kind) {
  'like' => tokens.primaryText,
  'fire' => tokens.bronze,
  'clap' => tokens.successText,
  'laugh' => tokens.goldAccent,
  'sad' => tokens.silver,
  'shock' => tokens.errorText,
  _ => tokens.textSecondary,
};

/// Kinds drawn as an emoji instead of an icon: the clap is the clapping
/// hands players know (decided 2026-10-07), not a party popper.
const Map<String, String> _reactionEmoji = <String, String>{
  'clap': '\u{1F44F}',
};

/// One reaction kind's mark at [size]: its emoji, or its icon in its colour.
class PredictionReactionGlyph extends StatelessWidget {
  /// Creates the mark of [kind].
  const PredictionReactionGlyph({
    required this.kind,
    required this.size,
    super.key,
  });

  /// The reaction kind.
  final String kind;

  /// The square it fills.
  final double size;

  @override
  Widget build(BuildContext context) {
    final String? emoji = _reactionEmoji[kind];
    if (emoji != null) {
      return SizedBox(
        width: size,
        height: size,
        child: FittedBox(
          child: Text(
            emoji,
            key: Key('reactionGlyph.$kind'),
            style: TextStyle(fontSize: size, height: 1),
          ),
        ),
      );
    }
    return Icon(
      predictionReactionLooks[kind]!.$1,
      size: size,
      color: predictionReactionColor(context.tokens, kind),
    );
  }
}

/// The kind [tally] received most, the first in [predictionReactionKinds]
/// order on a tie; null when it received none.
String? leadingReactionKind(PredictionReactionTallyDto tally) {
  String? best;
  int most = 0;
  for (final String kind in predictionReactionKinds) {
    final int count = tally.counts[kind] ?? 0;
    if (count > most) {
      most = count;
      best = kind;
    }
  }
  return best;
}

/// Opens the sheet for one cell of the board.
Future<void> showPredictionReactionSheet({
  required BuildContext context,
  required String seasonId,
  required String fixtureId,
  required String participantId,
  required String playerName,
  String? reportName,
  required String homeName,
  required String awayName,
  required int homeGoals,
  required int awayGoals,
  required bool isMine,
  DayHero? hero,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => PredictionReactionSheet(
      seasonId: seasonId,
      fixtureId: fixtureId,
      participantId: participantId,
      playerName: playerName,
      reportName: reportName,
      homeName: homeName,
      awayName: awayName,
      homeGoals: homeGoals,
      awayGoals: awayGoals,
      isMine: isMine,
      hero: hero,
    ),
  );
}

/// The sheet body; public so a widget test can pump it directly.
class PredictionReactionSheet extends ConsumerStatefulWidget
    implements NamedScreen {
  @override
  String get screenName => ScreenNames.predictionReactions;

  /// Creates the sheet for [participantId]'s prediction of [fixtureId].
  const PredictionReactionSheet({
    required this.seasonId,
    required this.fixtureId,
    required this.participantId,
    required this.playerName,
    this.reportName,
    required this.homeName,
    required this.awayName,
    required this.homeGoals,
    required this.awayGoals,
    required this.isMine,
    this.hero,
    super.key,
  });

  final String seasonId;
  final String fixtureId;
  final String participantId;
  final String playerName;

  /// The player's own name for the report / block menu, when [playerName]
  /// is the label shown for a blocked player (script 226).
  final String? reportName;
  final String homeName;
  final String awayName;
  final int homeGoals;
  final int awayGoals;

  /// The viewer's own prediction: its reactions are shown, none is given.
  final bool isMine;

  /// Set for an admin, or for the hero himself, when this prediction alone
  /// called the match exactly: the sheet then offers the hero of the day
  /// card (the special hero's on a double).
  final DayHero? hero;

  @override
  ConsumerState<PredictionReactionSheet> createState() =>
      _PredictionReactionSheetState();
}

class _PredictionReactionSheetState
    extends ConsumerState<PredictionReactionSheet> {
  FixturePredictionDistributionKey get _key =>
      (seasonId: widget.seasonId, fixtureId: widget.fixtureId);

  /// The board behind already carries the choice, so the sheet closes at
  /// once; a refused save is put back there and said under it.
  Future<void> _choose(String kind, String? mine) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    final Future<bool> saved = ref
        .read(predictionReactionsProvider(_key).notifier)
        .choose(widget.participantId, kind == mine ? null : kind);
    Navigator.of(context).pop();
    if (await saved) return;
    messenger?.showSnackBar(
      const SnackBar(
        key: Key('reactionSheet.error'),
        content: Text('تعذّر حفظ تفاعلك. حاول مرة أخرى.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    final PredictionReactionTallyDto? tally = ref
        .watch(predictionReactionsProvider(_key))
        .value
        ?.of(widget.participantId);
    final String? mine = tally?.mine;
    final TextStyle? names = text.bodyMedium?.copyWith(
      color: tokens.textSecondary,
    );
    final TextStyle? goals = text.titleMedium?.copyWith(
      color: tokens.textPrimary,
      fontWeight: FontWeight.w800,
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          key: const Key('reactionSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(
                  child: Text(
                    widget.isMine ? 'توقعك' : 'توقع ${widget.playerName}',
                    textAlign: TextAlign.center,
                    style: text.titleLarge?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!widget.isMine)
                  PlayerMenuButton(
                    displayName: widget.reportName ?? widget.playerName,
                    participantId: widget.participantId,
                    shownName: widget.playerName,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            // A Row follows the reading direction: home on the reading
            // side, as on the board's header and cells.
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(
                  child: Text(
                    widget.homeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: names,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text('${widget.homeGoals}', style: goals),
                Text(' - ', style: names),
                Text('${widget.awayGoals}', style: goals),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    widget.awayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: names,
                  ),
                ),
              ],
            ),
            if (widget.hero case final DayHero hero) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                key: const Key('reactionSheet.shareHero'),
                onPressed: () => unawaited(showDayHeroCard(context, hero)),
                icon: const Icon(Icons.emoji_events_rounded),
                label: Text('مشاركة بطاقة ${hero.title}'),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              widget.isMine
                  ? 'تفاعل اللاعبين مع توقعك'
                  : mine == null
                  ? 'تفاعل مع توقعه. يصله إشعار باسمك.'
                  : 'اضغط تفاعلك مرة أخرى لإزالته.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: tokens.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                for (final String kind in predictionReactionKinds)
                  _ReactionButton(
                    kind: kind,
                    count: tally?.counts[kind] ?? 0,
                    selected: kind == mine,
                    onTap: widget.isMine
                        ? null
                        : () => unawaited(_choose(kind, mine)),
                  ),
              ],
            ),
            if (widget.isMine) Flexible(child: _MyReactors(reactionsKey: _key)),
          ],
        ),
      ),
    );
  }
}

/// Who reacted to the viewer's own prediction, newest first: the name each
/// plays under, what they gave and when, on Riyadh's clock (decisions d1 and
/// d2 of `docs/handoff/prediction-reactors-plan.md`). Nothing is drawn while
/// the server answers, when it refuses, or when nobody reacted: the counts
/// above already say what there is to say. A player this phone blocked shows
/// as [blockedPlayerLabel].
class _MyReactors extends ConsumerWidget {
  const _MyReactors({required this.reactionsKey});

  final FixturePredictionDistributionKey reactionsKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<PredictionReactorDto> reactors = <PredictionReactorDto>[
      for (final PredictionReactorDto r
          in ref
                  .watch(myPredictionReactorsProvider(reactionsKey))
                  .value
                  ?.reactors ??
              const <PredictionReactorDto>[])
        if (predictionReactionLooks.containsKey(r.kind)) r,
    ];
    if (reactors.isEmpty) return const SizedBox.shrink();
    final Map<String, String> blocked = ref.watch(blockedPlayersProvider);
    final AppTokens tokens = context.tokens;
    final TextTheme text = context.text;
    final String unnamed = AppLocalizations.of(
      context,
    ).fixturePredictionsUnnamed;
    return Column(
      key: const Key('reactionSheet.reactors'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AppSpacing.lg),
        Text(
          '\u0645\u0646 \u062a\u0641\u0627\u0639\u0644 \u0645\u0639 \u062a\u0648\u0642\u0639\u0643',
          textAlign: TextAlign.center,
          style: text.titleSmall?.copyWith(
            color: tokens.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: reactors.length,
            itemBuilder: (BuildContext context, int index) {
              final PredictionReactorDto r = reactors[index];
              final String real = r.displayName.isEmpty
                  ? unnamed
                  : r.displayName;
              final String shown = blocked.containsKey(blockKeyOf(real))
                  ? blockedPlayerLabel
                  : real;
              final DateTime? at = r.reactedAt;
              return Padding(
                key: Key('reactionSheet.reactor.${r.participantId}'),
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: <Widget>[
                    PredictionReactionGlyph(
                      kind: r.kind,
                      size: AppSizes.iconMd,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            shown,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyMedium?.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                          if (at != null)
                            Text(
                              formatDayAndTime(context, at.toIso8601String()),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ReactionButton extends StatelessWidget {
  const _ReactionButton({
    required this.kind,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String kind;
  final int count;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String label = predictionReactionLooks[kind]!.$2;
    final Color color = selected ? tokens.primaryText : tokens.textSecondary;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs / 2),
        child: Semantics(
          button: true,
          selected: selected,
          label: count > 0 ? '$label $count' : label,
          excludeSemantics: true,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: Key('reactionSheet.kind.$kind'),
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  color: selected
                      ? tokens.primary.withValues(alpha: 0.16)
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? tokens.primary : tokens.border,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    PredictionReactionGlyph(kind: kind, size: AppSizes.iconLg),
                    const SizedBox(height: AppSpacing.xs),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: color,
                          fontSize: AppFontSize.s12,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    Text(
                      count > 0 ? '$count' : ' ',
                      key: Key('reactionSheet.count.$kind'),
                      style: TextStyle(
                        color: color,
                        fontSize: AppFontSize.s12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
