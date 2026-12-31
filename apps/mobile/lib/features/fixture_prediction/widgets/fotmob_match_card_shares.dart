// The split of everyone's calls (imp04a), moved as it was.
part of 'fotmob_match_card.dart';

/// The split of everyone's calls under a caption that says so (script
/// 119: shares): the home win share with its bar, the draw share in the
/// middle, the away win share with its bar, all in one neutral colour.
/// Once the result is in ([actual]) the share that called it turns green
/// and the other two step back. A [draw] of null (an older server)
/// leaves the middle empty and the two shares are the decisive ones.
class _OutcomeShares extends StatelessWidget {
  const _OutcomeShares({
    super.key,
    required this.home,
    required this.draw,
    required this.away,
    required this.homeName,
    required this.awayName,
    this.actual,
  });

  final int home;
  final int? draw;
  final int away;
  final String homeName;
  final String awayName;
  final _Outcome? actual;

  static const String _caption = 'كيف توقّع اللاعبون';
  static const String _winLabel = 'فوز';
  static const String _drawLabel = 'التعادل';

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final int? drawShare = draw;
    final _Outcome? result = actual;
    // Green and red for the two sides read as right and wrong before
    // anything was decided (2026-10-19): one neutral colour until the
    // result is in, then green for the share that called it.
    Color figure(_Outcome side) => result == null
        ? tokens.textPrimary
        : result == side
        ? tokens.successText
        : tokens.textSecondary;
    Color bar(_Outcome side) => result == null
        // script 133: neutral bars -- blue is for actions; a bar is lit
        // only once the result is in.
        ? tokens.textMuted
        : result == side
        ? tokens.success
        : tokens.textPrimary.withValues(alpha: AppOpacity.statusBorder);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          _caption,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: AppFontSize.s12,
            fontWeight: FontWeight.w600,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        // Each side's share over its team's name, not "win" twice
        // (script 131): the two wins read the same. The names take the
        // room the bars gave up; the voice still says "win".
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              flex: 6,
              child: _ShareFigure(
                percentage: home,
                // script 135: figure only -- the name is at the crest above it.
                label: '',
                color: figure(_Outcome.home),
                spoken: '$_winLabel $homeName $home%',
              ),
            ),
            // script 132: bar flex home -- the draw label beside its figure
            // take the room.
            Expanded(
              flex: 2,
              child: _ShareBar(
                fraction: home / 100,
                color: bar(_Outcome.home),
                fromStart: true,
              ),
            ),
            Expanded(
              flex: 6,
              child: drawShare == null
                  ? const SizedBox.shrink()
                  : _ShareFigure(
                      percentage: drawShare,
                      label: _drawLabel,
                      color: figure(_Outcome.draw),
                      spoken: '$_drawLabel $drawShare%',
                    ),
            ),
            // script 132: bar flex away.
            Expanded(
              flex: 2,
              child: _ShareBar(
                fraction: away / 100,
                color: bar(_Outcome.away),
                fromStart: false,
              ),
            ),
            Expanded(
              flex: 6,
              child: _ShareFigure(
                percentage: away,
                label: '',
                color: figure(_Outcome.away),
                spoken: '$_winLabel $awayName $away%',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// What the open card shows instead of the split until [minShareSample]
/// calls are in: the caption, and a line that says when the shares will
/// show (2026-10-19).
class _SharesPending extends StatelessWidget {
  const _SharesPending({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          _OutcomeShares._caption,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.s12,
            fontWeight: FontWeight.w600,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'تظهر نسب الجمهور بعد $minShareSample توقعات',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: AppFontSize.s13,
            fontWeight: FontWeight.w600,
            color: tokens.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// Which side a recorded result went to (script 119: outcome enum).
enum _Outcome { home, draw, away }

/// One share: the figure, beside its label when it has one (a win
/// share since script 135 is the figure only), on one line
/// (script 132: one-line share -- two lines made the card taller than the
/// FotMob one).
/// At large text the figure grows with the system text and is never
/// shrunk (UI-17); the label, then the figure, end in an ellipsis.
class _ShareFigure extends StatelessWidget {
  const _ShareFigure({
    required this.percentage,
    required this.label,
    required this.color,
    required this.spoken,
  });

  final int percentage;
  final String label;
  final Color color;
  final String spoken;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            ConstrainedBox(
              // figureFirst: never shrunk (UI-17); the label takes the rest.
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth.isFinite
                    ? math.max(0.0, constraints.maxWidth - AppSpacing.xs)
                    : double.infinity,
              ),
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  '$percentage%',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: AppFontSize.s16,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ),
            if (label.isNotEmpty) ...<Widget>[
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppFontSize.s12,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A share as a bar: a quiet track filled to [fraction], from the side of
/// its figure ([fromStart] for the home side).
class _ShareBar extends StatelessWidget {
  const _ShareBar({
    required this.fraction,
    required this.color,
    required this.fromStart,
  });

  final double fraction;
  final Color color;
  final bool fromStart;

  static const double _height = 8;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Container(
        height: _height,
        decoration: BoxDecoration(
          color: tokens.textPrimary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(_height / 2),
        ),
        alignment: fromStart
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        child: FractionallySizedBox(
          widthFactor: fraction < 0 ? 0.0 : (fraction > 1 ? 1.0 : fraction),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(_height / 2),
            ),
          ),
        ),
      ),
    );
  }
}
