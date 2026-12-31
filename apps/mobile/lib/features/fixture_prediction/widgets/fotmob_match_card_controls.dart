// Header, steppers and buttons (imp04b), moved as they were.
// ignore_for_file: unused_element
part of 'fotmob_match_card.dart';

/// The header row: league logo + name + (optional) kickoff time on the
/// leading (RTL: right) side, an "open leaderboard" icon button on the
/// trailing (RTL: left) side.
class _CardHeader extends StatelessWidget {
  const _CardHeader({
    this.showCompetition = true,
    required this.competitionId,
    required this.competitionName,
    required this.kickoffAt,
    required this.matchSpoken,
    required this.onOpenLeaderboard,
  });

  /// The match this header's ranking button belongs to, for a screen reader:
  /// every card repeated one "view leaderboard" (script 214, Accessibility
  /// Scanner, 2026-11-05).
  final String matchSpoken;

  final String competitionId;
  final String competitionName;

  final String? kickoffAt;
  final VoidCallback onOpenLeaderboard;

  /// NKscr07a: false where the league is already named above the card.
  final bool showCompetition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.tokens;
    final DateTime? kickoffLocal = kickoffAt == null
        ? null
        : DateTime.tryParse(kickoffAt!)?.toLocal();

    // A single Flexible wrapping the whole leading group (logo + name +
    // time), with the icon button as the row's only other, non-flex child
    // and MainAxisAlignment.spaceBetween pushing it to the far end. Using a
    // Spacer here instead would give the name and the Spacer an EQUAL share
    // of the leftover width (both are flex:1 by default), starving the name
    // of space it should get in full — that was the actual cause of the
    // truncation this replaces.
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Flexible(
          // The kickoff keeps its own width up to half the group, the name
          // takes the rest. A viewer whose date is not Riyadh's reads the
          // weekday after the time (`formatKickoffTime`): that longer label
          // overflowed the row at 320px and at large text (CI at 23:26 UTC,
          // 2026-10-10). Past half the group it now wraps to a second line.
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) => Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (showCompetition) const _CompetitionMark(),
                if (showCompetition) const SizedBox(width: AppSpacing.xs),
                if (showCompetition)
                  Flexible(
                    fit: FlexFit.loose,
                    child: Text(
                      competitionName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppFontSize.s12,
                        fontWeight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                if (kickoffLocal != null) ...<Widget>[
                  if (showCompetition) ...<Widget>[
                    const SizedBox(width: AppSpacing.xs),
                    Text('•', style: TextStyle(color: tokens.textMuted)),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth.isFinite
                          ? constraints.maxWidth / 2
                          : double.infinity,
                    ),
                    child: Text(
                      formatKickoffTime(context, kickoffAt!),
                      key: const Key('matchCard.kickoff'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AppFontSize.s13,
                        fontWeight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: '${l10n.viewLeaderboardTooltip} $matchSpoken',
          // script 123: a ranking, not a link out of the app.
          // Script 162: a way to a page, not an achievement -- secondary
          // grey, so gold on the card means a point won (was gold, 133).
          icon: Icon(Icons.leaderboard_rounded, color: tokens.textSecondary),
          iconSize: AppSizes.iconSm,
          constraints: const BoxConstraints(
            minWidth: AppSizes.minTouchTarget,
            minHeight: AppSizes.minTouchTarget,
          ),
          onPressed: onOpenLeaderboard,
        ),
      ],
    );
  }
}

/// The league's mark beside its name: a trophy, the same for every league
/// (script 266). The leagues' logos are their owners' marks and are no
/// longer drawn, from a file or from the provider's address; the name
/// beside it says which league. Initials would repeat "ال", the article,
/// for nearly every league here.
class _CompetitionMark extends StatelessWidget {
  const _CompetitionMark();

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.emoji_events_outlined,
      key: const Key('competitionMark'),
      size: 16,
      color: context.tokens.textMuted,
    );
  }
}

/// One side's crest + name — identity is resolved once by the parent card.
class _TeamColumn extends StatelessWidget {
  const _TeamColumn({
    required this.displayName,
    required this.crestSlug,
    required this.crestTeamId,
    required this.assetPath,
    required this.brandColor,
  });

  final String displayName;
  final String? crestSlug;
  final String? crestTeamId;
  final String? assetPath;
  final Color? brandColor;

  /// Local to this card so the shared `AppSizes.iconXl` token keeps its
  /// meaning for every other screen that reads it. 34 is the reference's
  /// own crest, measured off the screenshot: 91px wide at a 1080px/2.75x
  /// capture. The previous 56 was ~65% larger and was what made the card
  /// read as crest-first rather than score-first.
  static const double _crestSize = 34;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // No blurred halo: a blur shadow behind every crest was re-drawn on
        // every scrolled frame, two per card, which a low-end GPU felt
        // (frame stats, 2026-10-07). The size stays, so nothing moves.
        SizedBox(
          width: _crestSize + 10,
          height: _crestSize + 10,
          child: Center(
            child: TeamLogo(
              displayName: displayName,
              crestSlug: crestSlug,
              crestTeamId: crestTeamId,
              assetPath: assetPath,
              brandColor: brandColor,
              size: _crestSize,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        // Two lines at large text: one line cut long names (UI-18).
        Text(
          displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.s13,
            fontWeight: FontWeight.w700,
            color: tokens.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// The middle slot between the two [_TeamColumn]s before kickoff: the two
/// active [_ScoreStepper]s, pre-filled once predicted, with the saved check
/// over their gap. After kickoff the whole card is [_StartedBody].
class _MiddleSlot extends StatelessWidget {
  const _MiddleSlot({
    required this.homeName,
    required this.awayName,
    required this.homeGoals,
    required this.awayGoals,
    required this.enabled,
    required this.isConfirmed,
    required this.fixtureId,
    required this.onIncrementHome,
    required this.onDecrementHome,
    required this.onIncrementAway,
    required this.onDecrementAway,
  });

  final int? homeGoals;
  final int? awayGoals;
  final bool enabled;

  /// Whether the current pick is a confirmed one — either just submitted
  /// successfully, or matches an already-stored prediction. Drives the
  /// small checkmark badge between the two steppers.
  final bool isConfirmed;
  final String fixtureId;
  final VoidCallback onIncrementHome;
  final VoidCallback onDecrementHome;
  final VoidCallback onIncrementAway;
  final VoidCallback onDecrementAway;

  /// The sides' names, so each stepper says whose goals it changes.
  final String homeName;
  final String awayName;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _ScoreStepper(
              value: homeGoals,
              enabled: enabled,
              onIncrement: onIncrementHome,
              onDecrement: onDecrementHome,
              fixtureId: fixtureId,
              teamName: homeName,
              side: 'home',
            ),
            const SizedBox(width: AppSpacing.xs),
            _ScoreStepper(
              value: awayGoals,
              enabled: enabled,
              onIncrement: onIncrementAway,
              onDecrement: onDecrementAway,
              fixtureId: fixtureId,
              teamName: awayName,
              side: 'away',
            ),
          ],
        ),
        if (homeGoals != null && awayGoals != null)
          // Drawn over the steppers' inner edges: it never takes their tap.
          IgnorePointer(child: _ConfirmBadge(confirmed: isConfirmed)),
      ],
    );
  }
}

/// The circular badge that floats over the gap between the two
/// [_ScoreStepper]s once both sides have a value — centered on the whole
/// [_MiddleSlot] Stack, sized to match the reference card. Unconfirmed: an
/// outlined, muted check. Confirmed (server accepted the current prediction):
/// solid [AppTokens.primary] fill. No shadow in either state.
class _ConfirmBadge extends StatelessWidget {
  const _ConfirmBadge({required this.confirmed});

  final bool confirmed;

  static const double _size = 56;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.tokens;
    return Semantics(
      label: l10n.predictionScorePickedLabel,
      child: Transform.scale(
        scale: 0.5,
        child: AnimatedContainer(
          duration: AppMotion.standard,
          curve: AppMotion.emphasizedOut,
          width: _size,
          height: _size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            // Green means a saved prediction (2026-09-24, UI-26).
            color: confirmed
                ? tokens.success
                : tokens.textPrimary.withValues(alpha: 0.10),
            border: confirmed
                ? null
                : Border.all(
                    color: tokens.textPrimary.withValues(alpha: 0.12),
                    width: AppStroke.hairline,
                  ),
          ),
          // The check settles into place the moment the save lands.
          child: AnimatedScale(
            scale: confirmed ? 1 : 0.8,
            duration: AppMotion.standard,
            curve: Curves.easeOutBack,
            child: Icon(
              Icons.check_rounded,
              size: AppSizes.iconMd,
              color: confirmed ? tokens.onSuccess : tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// One side's numeric score stepper: `+` on top, the value (or "?" when
/// unset) in the middle, `-` on the bottom. `null` shows "?"; the first `+`
/// press moves it to `0`, the first `-` press from `null` (or from `0`) is a
/// no-op (never negative). Range `0..99`; a button at its boundary is
/// disabled visually ([AppOpacity.disabled]), never hidden.
///
/// The touch is the whole box split in two: the upper half adds, the lower
/// half takes away, 48px each -- the bands drawn with `+` and `-` were 26px
/// to touch (UI-01). The drawing keeps the same `+` / value / `-` order.
class _ScoreStepper extends StatelessWidget {
  const _ScoreStepper({
    required this.value,
    required this.enabled,
    required this.onIncrement,
    required this.onDecrement,
    required this.fixtureId,
    required this.teamName,
    required this.side,
  });

  final int? value;
  final bool enabled;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final String fixtureId;
  final String side;

  /// The side's name, read with each half: four controls on a card were
  /// all "increase" or "decrease" (Accessibility Scanner, 2026-10-28).
  final String teamName;

  // Measured off the reference screenshot (1080px capture, 2.75x): the
  // stepper box is 167px wide there, i.e. 61 logical, not 68. The height is
  // two 48px touch halves (UI-01) inside the hairline border, which takes
  // its width from each edge; the `+` / `-` bands keep the drawn 26.
  static const double _width = 61;
  static const double _height =
      AppSizes.minTouchTarget * 2 + AppStroke.hairline * 2;
  static const double _iconBand = 26;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.tokens;
    final bool canIncrement = enabled && (value ?? -1) < 99;
    final bool canDecrement = enabled && value != null && value! > 0;
    final Color divider = tokens.textPrimary.withValues(alpha: 0.06);

    return Container(
      width: _width,
      height: _height,
      decoration: BoxDecoration(
        color: tokens.textPrimary.withValues(alpha: 0.06),
        borderRadius: AppRadius.brCard,
        border: Border.all(
          color: tokens.textPrimary.withValues(alpha: 0.12),
          width: AppStroke.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Column(
            children: <Widget>[
              Expanded(
                child: _StepperZone(
                  key: Key('currentMonthFixtures.$side.increment.$fixtureId'),
                  icon: Icons.add_rounded,
                  tooltip: '${l10n.scoreStepperIncreaseTooltip} $teamName',
                  band: _iconBand,
                  alignment: Alignment.topCenter,
                  onTap: canIncrement ? onIncrement : null,
                ),
              ),
              Expanded(
                child: _StepperZone(
                  key: Key('currentMonthFixtures.$side.decrement.$fixtureId'),
                  icon: Icons.remove_rounded,
                  tooltip: '${l10n.scoreStepperDecreaseTooltip} $teamName',
                  band: _iconBand,
                  alignment: Alignment.bottomCenter,
                  onTap: canDecrement ? onDecrement : null,
                ),
              ),
            ],
          ),
          // The dividers and the value sit over the two halves and never
          // take a tap from them.
          IgnorePointer(
            child: Column(
              children: <Widget>[
                const SizedBox(height: _iconBand),
                Divider(
                  height: AppStroke.hairline,
                  thickness: AppStroke.hairline,
                  color: divider,
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      value?.toString() ?? '?',
                      key: Key('currentMonthFixtures.$side.value.$fixtureId'),
                      style: TextStyle(
                        fontSize: AppFontSize.s20,
                        fontWeight: FontWeight.w800,
                        color: value == null
                            ? tokens.textMuted
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
                Divider(
                  height: AppStroke.hairline,
                  thickness: AppStroke.hairline,
                  color: divider,
                ),
                const SizedBox(height: _iconBand),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One touch half of a [_ScoreStepper]: the whole half is the target, and
/// its icon is drawn in the [band] at its outer edge ([alignment]).
class _StepperZone extends StatelessWidget {
  const _StepperZone({
    required this.icon,
    required this.tooltip,
    required this.band,
    required this.alignment,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final double band;
  final Alignment alignment;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final VoidCallback? tap = onTap;
    final bool enabled = tap != null;
    return Opacity(
      opacity: enabled ? 1 : AppOpacity.disabled,
      // A button of its own, read "disabled" at 0 or 99: it had no button
      // role, and a disabled half lent its name to the whole card
      // (Accessibility Scanner, 2026-10-28).
      child: Semantics(
        container: true,
        button: true,
        enabled: enabled,
        child: Tooltip(
          message: tooltip,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              // A selection tick per step, so a fast run of taps can be
              // counted by feel.
              onTap: tap == null
                  ? null
                  : () {
                      unawaited(HapticFeedback.selectionClick());
                      tap();
                    },
              child: SizedBox.expand(
                child: Align(
                  alignment: alignment,
                  child: SizedBox(
                    height: band,
                    width: double.infinity,
                    child: Icon(
                      icon,
                      size: AppSizes.iconSm,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The started card's "everyone's predictions" button, centred under the
/// split of everyone's calls.
/// Also on the match details page (scr17).
class RevealPredictionsButton extends StatelessWidget {
  const RevealPredictionsButton({
    super.key,
    required this.fixtureId,
    required this.onTap,
    required this.matchSpoken,
    this.fill = false,
  });

  final String fixtureId;

  /// The match, so a screen reader hears whose predictions the button opens.
  final String matchSpoken;
  final VoidCallback onTap;

  /// Fills its slot, half of a finished card's row (script 119), instead
  /// of standing at its own 200px.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _OutlinedAction(
      actionKey: Key('currentMonthFixtures.reveal.$fixtureId'),
      icon: Icons.groups_rounded,
      label: l10n.fixturePredictionsButton,
      spokenLabel: '${l10n.fixturePredictionsButton} $matchSpoken',
      fill: fill,
      onTap: onTap,
    );
  }
}

/// An outlined action under a started card (script 119: actions): the way
/// to everyone's calls and, once the match is over, to its details.
class _OutlinedAction extends StatelessWidget {
  const _OutlinedAction({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.fill = false,
    this.spokenLabel,
  });

  final Key actionKey;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool fill;

  /// What a screen reader hears instead of [label], when the label alone
  /// does not say which match the action is for.
  final String? spokenLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      container: true,
      button: true,
      label: spokenLabel ?? label,
      // An InkWell, not a bare GestureDetector: on the web it takes keyboard
      // focus (Tab, then Enter) and shows the pointer hand (UI-25).
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: actionKey,
          borderRadius: AppRadius.brButton,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            onTap();
          },
          // A 48 touch target around the 36px button (UI-16).
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.minTouchTarget,
            ),
            child: Center(
              child: Container(
                // Wide enough to read as the card's one action under the
                // split (design of 2026-10-07), or the whole of its slot.
                constraints: BoxConstraints(
                  minHeight: _DoubleGlowButton._height,
                  minWidth: fill ? double.infinity : 200.0,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: AppRadius.brButton,
                  // A quiet tint, not a frame (script 128): two framed
                  // buttons under a finished card read heavier than its
                  // score. The label keeps the action blue.
                  color: tokens.primary.withValues(alpha: 0.10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(
                      icon,
                      size: AppSizes.iconSm,
                      color: tokens.primaryText,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    // Drawn only: the Semantics above names the button;
                    // read again, the text doubled the name (Accessibility
                    // Scanner, 2026-10-28).
                    Flexible(
                      child: ExcludeSemantics(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: AppFontSize.s12,
                            color: tokens.primaryText,
                          ),
                        ),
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

/// The "make it double" toggle: a quiet outline by default (decided
/// 2026-10-07: a solid blue drew the eye before the teams), and once
/// selected a deeper blue gradient with a gold rim, a
/// filled white bolt and a soft glow. The bolt was gold until 2026-10-15:
/// 1.1:1 on the light theme's blue, 2.8:1 on the dark one, under the 3:1 an
/// icon needs; it now takes the label's white (6.7:1 and 4.5:1). The gradient runs from the action blue
/// DOWN, never up to the brighter blue: white on `primaryLight` is 3.6:1,
/// under WCAG AA for a 12px label. The state is never colour-alone -- the
/// rim and the icon change with it (accessibility). Reuses the same key the
/// prior chip design used (`currentMonthFixtures.double.$fixtureId`).
/// Since script 128 it takes its own width at the start of the card's
/// last row, and says when the day's double is on another match.
class _DoubleGlowButton extends StatelessWidget {
  const _DoubleGlowButton({
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.fixtureId,
    required this.matchLabel,
    this.takenElsewhere = false,
  });

  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final String fixtureId;

  /// The match it doubles, read after its label: one toggle per card, all
  /// read the same (Accessibility Scanner, 2026-10-28).
  final String matchLabel;

  /// Another match of the same Riyadh day holds the player's double: the
  /// toggle reads [_takenLabel] at full strength, so it can be read, and
  /// takes no tap.
  final bool takenElsewhere;

  static const String _takenLabel = 'مضاعفة اليوم مستخدمة';

  static const double _height = 36;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.tokens;
    final String label = takenElsewhere
        ? _takenLabel
        : l10n.predictionMakeItDoubleLabel;
    // Script 162: unselected, the toggle is a quiet secondary outline on
    // every card; gold marks it only once chosen (its rim), so gold keeps
    // meaning a reward. Was gold unselected (script 133).
    final Color unselectedInk = tokens.textSecondary;
    final Color unselectedRim = tokens.controlBorder;

    return Opacity(
      opacity: enabled || takenElsewhere ? 1 : AppOpacity.disabled,
      child: Semantics(
        // Its own node: with its text drawn only, the toggle merged into
        // the card, and the whole card read as one button.
        container: true,
        button: true,
        selected: selected,
        label: '$label $matchLabel',
        // An InkWell, not a bare GestureDetector: on the web it takes
        // keyboard focus (Tab, then Enter) and shows the pointer hand (UI-25).
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: Key('currentMonthFixtures.double.$fixtureId'),
            borderRadius: AppRadius.brButton,
            onTap: enabled
                ? () {
                    unawaited(HapticFeedback.selectionClick());
                    onTap();
                  }
                : null,
            // A 48 touch target around the 36px button (UI-16); the label
            // wraps at large text instead of being cut (UI-18).
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              // Its own width, not the row's (script 128).
              child: Align(
                widthFactor: 1,
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  constraints: const BoxConstraints(minHeight: _height),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    // No alignment above: it stretched the toggle to the
                    // width it was given (script 128).
                    borderRadius: AppRadius.brButton,
                    color: selected ? null : Colors.transparent,
                    // The gradient made for onPrimary ink: 7:1 or better
                    // across it in both themes (script 162).
                    gradient: selected ? tokens.actionGradient : null,
                    border: Border.all(
                      color: selected ? tokens.goldAccent : unselectedRim,
                      width: selected ? 1.5 : AppStroke.hairline,
                    ),
                    boxShadow: selected
                        ? <BoxShadow>[
                            BoxShadow(
                              color: tokens.primary.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : const <BoxShadow>[],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        selected ? Icons.bolt_rounded : Icons.bolt_outlined,
                        size: AppSizes.iconSm,
                        color: selected ? tokens.onPrimary : unselectedInk,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      // Drawn only: the Semantics above names the toggle;
                      // read again, the text doubled the name
                      // (Accessibility Scanner, 2026-10-28).
                      Flexible(
                        child: ExcludeSemantics(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: AppFontSize.s12,
                              color: selected
                                  ? tokens.onPrimary
                                  : unselectedInk,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
