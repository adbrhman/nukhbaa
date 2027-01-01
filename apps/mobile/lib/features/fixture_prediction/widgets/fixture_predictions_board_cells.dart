// The header, name and prediction cells, the reaction summary and the
// verdict mark (imp05c), moved as they were.
part of 'fixture_predictions_board_page.dart';

class _HeaderBox extends StatelessWidget {
  const _HeaderBox({
    required this.child,
    required this.height,
    this.width,
    this.divided = false,
  });

  final Widget child;
  final double height;
  final double? width;

  /// Draws the line the cells below draw between two columns.
  final bool divided;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        border: Border(bottom: BorderSide(color: tokens.border)),
      ),
      // Over the box: as part of the decoration it would push the header
      // off the centre of its cells.
      foregroundDecoration: divided
          ? BoxDecoration(
              border: Border(
                left: BorderSide(color: tokens.border.withValues(alpha: 0.5)),
              ),
            )
          : null,
      child: child,
    );
  }
}

class _MatchHeader extends StatelessWidget {
  const _MatchHeader({required this.column, required this.height});

  final _Column column;
  final double height;

  /// One side on its own line: side by side in one line, both names were
  /// cut.
  Widget _team(String name, TextStyle style) => Text(
    name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    style: style,
  );

  /// The recorded result under its two sides, in the cells' own order. At
  /// the end of each name it read as part of the next column.
  Widget _result(int home, int away, TextStyle style, Color dash) {
    final TextStyle digits = style.copyWith(fontWeight: FontWeight.w800);
    // Scaled down: at large text the three outgrow the column.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        key: Key('fixturePredictions.result.${column.fixture.fixtureId}'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('$home', style: digits),
          Text(' - ', style: style.copyWith(color: dash)),
          Text('$away', style: digits),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle style = TextStyle(
      color: tokens.textPrimary,
      fontWeight: FontWeight.w700,
      fontSize: AppFontSize.s12,
      height: 1.3,
    );
    final int? home = column.resultHomeGoals;
    final int? away = column.resultAwayGoals;
    final bool recorded = home != null && away != null;
    final String versus = AppLocalizations.of(context).versusShort;
    final String result = recorded
        ? '\nالنتيجة: ${column.homeName} $home، ${column.awayName} $away'
        : '';
    return _HeaderBox(
      width: _cellWidth,
      height: height,
      divided: true,
      // Scaled down rather than overflowing when large text meets the box.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: _cellWidth - AppSpacing.xs * 2,
          child: Column(
            key: Key('fixturePredictions.header.${column.fixture.fixtureId}'),
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Read once as "home vs away": as separate texts the sides
              // were read alone (script 170).
              Semantics(
                container: true,
                label: '${column.homeName} $versus ${column.awayName}$result',
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _team(column.homeName, style),
                      _team(column.awayName, style),
                      if (recorded)
                        _result(home, away, style, tokens.textMuted),
                    ],
                  ),
                ),
              ),
              if (column.loading)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.xs),
                  child: SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (column.failed)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Tooltip(
                    message: column.errorText ?? '',
                    child: InkWell(
                      key: Key(
                        'fixturePredictions.retry.${column.fixture.fixtureId}',
                      ),
                      onTap: column.onRetry,
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: AppSizes.iconXs,
                        color: tokens.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NameCell extends StatelessWidget {
  const _NameCell({required this.player});

  final _Player player;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    // Two lines while they fit the row, so a long name and "(you)" show.
    const double lineHeight = 1.3;
    final double twoLines =
        MediaQuery.textScalerOf(context).scale(AppFontSize.s13) *
        lineHeight *
        2;
    return Container(
      key: Key('fixturePredictions.row.${player.participantId}'),
      height: _rowHeight,
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        color: player.isMine ? tokens.primary.withValues(alpha: 0.12) : null,
        border: Border(bottom: BorderSide(color: tokens.border)),
      ),
      child: Text(
        player.isMine ? l10n.fixturePredictionsMine(player.name) : player.name,
        maxLines: twoLines <= _rowHeight - 4 ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          height: lineHeight,
          color: tokens.textPrimary,
          fontWeight: player.isMine ? FontWeight.w700 : FontWeight.w500,
          fontSize: AppFontSize.s13,
        ),
      ),
    );
  }
}

class _PredictionCell extends StatelessWidget {
  const _PredictionCell({
    required this.column,
    required this.player,
    required this.invites,
    this.hero,
  });

  final _Column column;
  final _Player player;
  final bool invites;

  /// Set on the hero of the day's cell, for an admin or the hero himself.
  final DayHero? hero;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final FixturePredictionDto? prediction =
        column.predictions[player.participantId];
    final ParticipantFixtureScoreDto? score =
        column.scores[player.participantId];
    final TextStyle digits = TextStyle(
      color: tokens.textPrimary,
      fontWeight: FontWeight.w800,
      fontSize: AppFontSize.s14,
    );
    final PredictionReactionTallyDto? tally = column.reactions?.of(
      player.participantId,
    );
    final Widget cell = Container(
      key: Key(
        'fixturePredictions.cell.${column.fixture.fixtureId}.${player.participantId}',
      ),
      width: _cellWidth,
      height: _rowHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: player.isMine ? tokens.primary.withValues(alpha: 0.12) : null,
        border: Border(
          bottom: BorderSide(color: tokens.border),
          left: BorderSide(color: tokens.border.withValues(alpha: 0.5)),
        ),
      ),
      child: prediction == null
          ? Text('—', style: TextStyle(color: tokens.textMuted))
          // Scaled down rather than clipped when large text meets the
          // fixed row height.
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // A Row follows the reading direction: the home goals
                      // sit on the home team's side of the header above.
                      Text('${prediction.homeGoals}', style: digits),
                      Text(' - ', style: TextStyle(color: tokens.textMuted)),
                      Text('${prediction.awayGoals}', style: digits),
                      const SizedBox(width: AppSpacing.xs),
                      // Icons on the web, where the emoji font may never
                      // arrive (audit L-53).
                      EmojiMark(
                        verdictMark(
                          isDouble: prediction.isDouble,
                          score: score,
                        ),
                        textKey: Key(
                          'fixturePredictions.mark.${column.fixture.fixtureId}.${player.participantId}',
                        ),
                        style: const TextStyle(fontSize: AppFontSize.s13),
                      ),
                      if (hero != null)
                        Icon(
                          Icons.emoji_events_rounded,
                          key: Key(
                            'fixturePredictions.heroMark.${column.fixture.fixtureId}.${player.participantId}',
                          ),
                          size: AppSizes.iconInline,
                          color: tokens.goldAccent,
                        ),
                    ],
                  ),
                  if (tally != null && tally.total > 0)
                    _ReactionSummary(
                      key: Key(
                        'fixturePredictions.reactions.${column.fixture.fixtureId}.${player.participantId}',
                      ),
                      tally: tally,
                    )
                  // Shows that the cell can be tapped to react.
                  else if (invites && !player.isMine)
                    Icon(
                      Icons.add_reaction_outlined,
                      key: Key(
                        'fixturePredictions.reactable.${column.fixture.fixtureId}.${player.participantId}',
                      ),
                      size: AppSizes.iconInline,
                      color: tokens.textMuted,
                    ),
                ],
              ),
            ),
    );
    if (prediction == null) return cell;
    // Every prediction on the board can be reacted to (migration 0094);
    // the viewer's own shows what it received.
    // One button per prediction, its player and match read before the
    // score: as the bare score ("1 - 2") many cells read alike
    // (Accessibility Scanner, 2026-10-28; script 170).
    return Semantics(
      container: true,
      button: true,
      label:
          '${player.name}\n${column.homeName} ${AppLocalizations.of(context).versusShort} ${column.awayName}',
      child: InkWell(
        onTap: () {
          column.onTouch();
          unawaited(
            showPredictionReactionSheet(
              context: context,
              seasonId: column.fixture.seasonId,
              fixtureId: column.fixture.fixtureId,
              participantId: player.participantId,
              playerName: player.name,
              reportName: player.realName,
              homeName: column.homeName,
              awayName: column.awayName,
              homeGoals: prediction.homeGoals,
              awayGoals: prediction.awayGoals,
              isMine: player.isMine,
              hero: hero,
            ),
          );
        },
        child: cell,
      ),
    );
  }
}

/// What a prediction received, under its score: the kind given most, in
/// its own colour, and how many reactions in all, in blue when the viewer
/// gave one of them.
class _ReactionSummary extends StatelessWidget {
  const _ReactionSummary({required this.tally, super.key});

  final PredictionReactionTallyDto tally;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color color = tally.mine == null
        ? tokens.textSecondary
        : tokens.primaryText;
    final String? kind = leadingReactionKind(tally);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (kind != null)
          PredictionReactionGlyph(kind: kind, size: AppSizes.iconInline),
        const SizedBox(width: 2),
        Text(
          '${tally.total}',
          style: TextStyle(
            color: color,
            fontSize: AppFontSize.s11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// The verdict beside a predicted score, from the server's grade alone:
/// points earned -> ✅ (⚡🔥 on a double); graded with no points -> ❌;
/// not graded yet -> nothing (⚡ alone on a double).
String verdictMark({
  required bool isDouble,
  required ParticipantFixtureScoreDto? score,
}) {
  if (score == null) return isDouble ? '⚡' : '';
  if (score.points > 0) return isDouble ? '⚡🔥' : '✅';
  return '❌';
}
