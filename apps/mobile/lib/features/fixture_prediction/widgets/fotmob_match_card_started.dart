// The card after kickoff (imp04a), moved as it was.
part of 'fotmob_match_card.dart';

/// Where a started match stands, for its header chip.
enum _MatchPhase {
  /// In play: a red "live" chip and the minute.
  live,

  /// Played (or past its live window) with no recorded result yet.
  awaitingResult,

  /// The result is recorded (or the call already graded).
  over,
}

/// The card after kickoff (design of 2026-10-07): the league and the live
/// chip with the minute, the two sides around the score in a box, the
/// player's own call between the two names, the split of everyone's calls
/// -- home win, draw, away win -- and the button to everyone's predictions.
///
/// Nothing here is computed: the score is the provider's running one or the
/// recorded result, the split comes from the server with the feed item.
class _StartedBody extends StatelessWidget {
  const _StartedBody({
    this.showCompetition = true,
    required this.item,
    required this.home,
    required this.away,
    required this.myPrediction,
    required this.isGraded,
    required this.grade,
    required this.points,
    required this.onOpenPredictions,
    this.onOpenDetails,
  });

  final CurrentMonthFixtureItemDto item;
  final ResolvedTeamIdentity home;
  final ResolvedTeamIdentity away;
  final FixturePredictionDto? myPrediction;
  final bool isGraded;
  final String? grade;
  final int? points;
  final VoidCallback onOpenPredictions;

  /// Opens the match details page; shown once the result is recorded.
  final VoidCallback? onOpenDetails;

  SeasonFixtureCardDto get _fixture => item.fixture;

  /// NKscr07a: false where the league is already named above the card.
  final bool showCompetition;

  @override
  Widget build(BuildContext context) {
    final String fixtureId = _fixture.fixtureId;
    final String matchSpoken = _matchSpoken(
      context,
      home.displayName,
      away.displayName,
    );
    final bool recorded =
        item.resultHomeGoals != null && item.resultAwayGoals != null;
    final int? homeGoals = recorded ? item.resultHomeGoals : item.liveHomeGoals;
    final int? awayGoals = recorded ? item.resultAwayGoals : item.liveAwayGoals;
    final bool hasScore = homeGoals != null && awayGoals != null;
    // The result once it is recorded: the loser's name steps back and the
    // share of calls that got it right stays lit (script 119: outcome).
    final int? homeResult = item.resultHomeGoals;
    final int? awayResult = item.resultAwayGoals;
    final _Outcome? outcome = homeResult == null || awayResult == null
        ? null
        : homeResult > awayResult
        ? _Outcome.home
        : homeResult < awayResult
        ? _Outcome.away
        : _Outcome.draw;
    final _MatchPhase phase = recorded || isGraded
        ? _MatchPhase.over
        : hasScore
        ? ((item.liveFinished ?? false)
              ? _MatchPhase.awaitingResult
              : _MatchPhase.live)
        : (isFixtureLive(_fixture.kickoffAt)
              ? _MatchPhase.live
              : _MatchPhase.awaitingResult);

    // The split of everyone's calls: three-way from a server that sends
    // it, the two decisive shares from an older one; never over a handful
    // of calls (minShareSample).
    final int? total = item.totalPredictions;
    final int? decisive = item.decisivePredictions;
    final bool threeWay = total != null;
    final bool showShares = threeWay
        ? total >= minShareSample
        : item.homeWinPercentage != null &&
              (decisive == null || decisive >= minShareSample);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _StartedHeader(
          competitionId: item.competitionId,
          competitionName: _fixture.leagueName ?? item.competitionName,
          showCompetition: showCompetition,
          phase: phase,
          minute: phase == _MatchPhase.live ? item.liveMinute : null,
          fixtureId: fixtureId,
        ),
        const SizedBox(height: AppSpacing.md),
        _ScoreRow(
          fixtureId: fixtureId,
          home: home,
          away: away,
          homeGoals: homeGoals,
          awayGoals: awayGoals,
          // script 119: the loser steps back.
          outcome: outcome,
        ),
        // A live match whose feed carries no running score: a lone dash
        // did not say whether it was goalless or the score was not
        // coming (2026-10-19).
        if (phase == _MatchPhase.live && !hasScore)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'لا تتوفر نتيجة مباشرة حتى الآن',
              key: Key('currentMonthFixtures.liveNoScore.$fixtureId'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontSize.s12,
                fontWeight: FontWeight.w600,
                color: context.tokens.textSecondary,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        CallStrip(
          fixtureId: fixtureId,
          prediction: myPrediction,
          grade: isGraded ? grade : null,
          points: isGraded ? points : null,
        ),
        if (showShares) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _OutcomeShares(
            key: Key('currentMonthFixtures.outcomeShares.$fixtureId'),
            home: threeWay
                ? (item.homeOutcomeShare ?? 0)
                : (item.homeWinPercentage ?? 0),
            draw: threeWay ? (item.drawOutcomeShare ?? 0) : null,
            away: threeWay
                ? (item.awayOutcomeShare ?? 0)
                : (item.awayWinPercentage ?? 0),
            homeName: home.displayName,
            awayName: away.displayName,
            // script 119: the share that called the result stays lit.
            actual: outcome,
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        // script 119: once the match is over the two ways out share one
        // row; each half wraps its own label at large text.
        if (recorded && onOpenDetails != null)
          Row(
            children: <Widget>[
              Expanded(
                child: RevealPredictionsButton(
                  fixtureId: fixtureId,
                  onTap: onOpenPredictions,
                  matchSpoken: matchSpoken,
                  fill: true,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _OutlinedAction(
                  actionKey: Key('currentMonthFixtures.details.$fixtureId'),
                  icon: Icons.timeline_rounded,
                  label: 'تفاصيل المباراة',
                  spokenLabel: 'تفاصيل المباراة $matchSpoken',
                  fill: true,
                  onTap: onOpenDetails!,
                ),
              ),
            ],
          )
        else
          Center(
            child: RevealPredictionsButton(
              fixtureId: fixtureId,
              onTap: onOpenPredictions,
              matchSpoken: matchSpoken,
            ),
          ),
      ],
    );
  }
}

/// The started card's header: the league on the leading side, the match
/// status (and, while live, the minute) on the trailing side.
class _StartedHeader extends StatelessWidget {
  const _StartedHeader({
    this.showCompetition = true,
    required this.competitionId,
    required this.competitionName,
    required this.phase,
    required this.minute,
    required this.fixtureId,
  });

  final String competitionId;
  final String competitionName;
  final _MatchPhase phase;
  final int? minute;
  final String fixtureId;

  /// NKscr07a: false where the league is already named above the card.
  final bool showCompetition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bool live = phase == _MatchPhase.live;
    final String label = switch (phase) {
      _MatchPhase.live => l10n.fixturesLiveLabel,
      _MatchPhase.awaitingResult => l10n.predictionPendingResultLabel,
      _MatchPhase.over => 'انتهت',
    };
    final int? clock = minute;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) => _row(
        context,
        width: constraints.maxWidth,
        label: label,
        live: live,
        clock: clock,
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required double width,
    required String label,
    required bool live,
    required int? clock,
  }) {
    final tokens = context.tokens;
    return Row(
      children: <Widget>[
        if (showCompetition) const _CompetitionMark(),
        if (showCompetition) const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            showCompetition ? competitionName : '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppFontSize.s13,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        if (clock != null) ...<Widget>[
          Text(
            "$clock'",
            key: Key('currentMonthFixtures.liveMinute.$fixtureId'),
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: AppFontSize.s16,
              fontWeight: FontWeight.w800,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        // At most half the header, so a long status ("result pending")
        // at large text ends in an ellipsis instead of overflowing.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width / 2),
          child: Container(
            key: Key('currentMonthFixtures.liveStatus.$fixtureId'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: live ? tokens.errorContainer : tokens.surfaceHigh,
              borderRadius: BorderRadius.circular(AppSizes.pillRadius),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppFontSize.s13,
                      fontWeight: FontWeight.w700,
                      color: live ? tokens.errorText : tokens.textSecondary,
                    ),
                  ),
                ),
                if (live) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  // Steady, never pulsing: an animation here would repaint
                  // the whole screen every frame of the match.
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One side of a started match: its name and crest in a line, the crest
/// toward the score. [crestFirst] puts the crest first in reading order
/// (the second side, whose crest sits next to the score box).
class _StartedSide extends StatelessWidget {
  const _StartedSide({
    required this.fixtureId,
    required this.team,
    required this.crestFirst,
    this.dimmed = false,
  });

  final String fixtureId;
  final ResolvedTeamIdentity team;
  final bool crestFirst;

  /// The losing side once the result is in: its name steps back (script
  /// 119: dimmed).
  final bool dimmed;

  static const double _crestSize = 34;

  /// The narrowest a side may be: its crest, the gap and room for the
  /// start of the name.
  static const double minWidth = _crestSize + AppSpacing.sm + AppSpacing.xl;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final Widget crest = TeamLogo(
      displayName: team.displayName,
      crestSlug: team.crestSlug,
      crestTeamId: team.crestTeamId,
      assetPath: team.assetPath,
      brandColor: team.brandColor,
      size: _crestSize,
    );
    final Widget name = Flexible(
      child: Text(
        team.displayName,
        key: Key(
          'currentMonthFixtures.side.$fixtureId.${crestFirst ? 'away' : 'home'}',
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: crestFirst ? TextAlign.start : TextAlign.end,
        style: TextStyle(
          fontSize: AppFontSize.s15,
          fontWeight: FontWeight.w700,
          color: dimmed ? tokens.textSecondary : tokens.textPrimary,
        ),
      ),
    );
    return Row(
      mainAxisAlignment: crestFirst
          ? MainAxisAlignment.start
          : MainAxisAlignment.end,
      children: crestFirst
          ? <Widget>[crest, const SizedBox(width: AppSpacing.sm), name]
          : <Widget>[name, const SizedBox(width: AppSpacing.sm), crest],
    );
  }
}

/// The two sides around the score. At large text the framed score would
/// leave the sides no room for their crests (UI audit, text scale x2.0),
/// so the score drops under the sides instead of overflowing them.
class _ScoreRow extends StatelessWidget {
  const _ScoreRow({
    required this.fixtureId,
    required this.home,
    required this.away,
    required this.homeGoals,
    required this.awayGoals,
    this.outcome,
  });

  final String fixtureId;
  final ResolvedTeamIdentity home;
  final ResolvedTeamIdentity away;
  final int? homeGoals;
  final int? awayGoals;

  /// The recorded result's side, null until then (script 119: row).
  final _Outcome? outcome;

  @override
  Widget build(BuildContext context) {
    final Widget score = _ScoreBox(
      fixtureId: fixtureId,
      home: homeGoals,
      away: awayGoals,
    );
    // script 119: sides; the loser's name steps back once the result is in.
    final Widget homeSide = _StartedSide(
      fixtureId: fixtureId,
      team: home,
      crestFirst: false,
      dimmed: outcome == _Outcome.away,
    );
    final Widget awaySide = _StartedSide(
      fixtureId: fixtureId,
      team: away,
      crestFirst: true,
      dimmed: outcome == _Outcome.home,
    );
    final double inline =
        _ScoreBox.widthOf(context, homeGoals, awayGoals) +
        2 * AppSpacing.sm +
        2 * _StartedSide.minWidth;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (inline <= constraints.maxWidth) {
          return Row(
            children: <Widget>[
              Expanded(child: homeSide),
              const SizedBox(width: AppSpacing.sm),
              score,
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: awaySide),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(child: homeSide),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: awaySide),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Center(child: score),
          ],
        );
      },
    );
  }
}

/// The score between the two sides, in a framed box: the running score
/// while live, the recorded one once over, a dash before the first update.
class _ScoreBox extends StatelessWidget {
  const _ScoreBox({required this.fixtureId, this.home, this.away});

  final String fixtureId;
  final int? home;
  final int? away;

  static const EdgeInsets _padding = EdgeInsets.symmetric(
    horizontal: AppSpacing.lg,
    vertical: AppSpacing.xs,
  );

  static String _label(BuildContext context, int? home, int? away) =>
      home != null && away != null
      ? orientedScoreLabel(context, home, away)
      : '-';

  static TextStyle _style(BuildContext context) => TextStyle(
    fontSize: AppFontSize.s26,
    fontWeight: FontWeight.w800,
    color: context.tokens.textPrimary,
    height: 1.2,
  );

  /// The box's width at the reader's text size: the score as it will be
  /// laid out, its padding and the frame on both sides.
  static double widthOf(BuildContext context, int? home, int? away) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: _label(context, home, away),
        style: DefaultTextStyle.of(context).style.merge(_style(context)),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width + _padding.horizontal + 2;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bool known = home != null && away != null;
    return Container(
      key: known ? Key('currentMonthFixtures.liveScore.$fixtureId') : null,
      padding: _padding,
      decoration: BoxDecoration(
        borderRadius: AppRadius.brButton,
        border: Border.all(color: tokens.border),
      ),
      child: Text(
        _label(context, home, away),
        textDirection: TextDirection.ltr,
        style: _style(context),
      ),
    );
  }
}

/// The player's own call under the score. Before the grade, "your call
/// 2 - 1" (a bolt on the day's double) in a framed strip; without a call,
/// the strip says so. Once graded, the strip leads with the points -- the
/// one number a player comes back for, the largest on the strip (script
/// 128) -- then the verdict in the history's words and the call, on a fill
/// that follows the verdict: green for the exact score, gold for an exact
/// double, red for a miss, neutral otherwise. The words say it too, so the
/// colour is never alone. The points are the server's, never recomputed.
class CallStrip extends StatelessWidget {
  const CallStrip({
    super.key,
    required this.fixtureId,
    required this.prediction,
    required this.grade,
    required this.points,
  });

  final String fixtureId;
  final FixturePredictionDto? prediction;
  final String? grade;
  final int? points;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tokens = context.tokens;
    final TextStyle labelStyle = TextStyle(
      fontSize: AppFontSize.s12,
      fontWeight: FontWeight.w600,
      color: tokens.textSecondary,
    );
    final BoxDecoration frame = BoxDecoration(
      borderRadius: AppRadius.brButton,
      border: Border.all(color: tokens.border),
    );
    const EdgeInsets padding = EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.sm,
    );
    final FixturePredictionDto? call = prediction;
    if (call == null) {
      return Container(
        padding: padding,
        decoration: frame,
        child: Text(
          'لم تتوقّع',
          textAlign: TextAlign.center,
          style: labelStyle,
        ),
      );
    }
    final int? earned = points;
    // A Wrap: at large text the score drops under "your call" instead of
    // squeezing it.
    final Widget callLine = Wrap(
      key: Key('currentMonthFixtures.myCall.$fixtureId'),
      alignment: earned == null ? WrapAlignment.center : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: <Widget>[
        Text(l10n.matchCardYourCall, style: labelStyle),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              orientedScoreLabel(context, call.homeGoals, call.awayGoals),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: AppFontSize.s16,
                fontWeight: FontWeight.w800,
                color: tokens.textPrimary,
              ),
            ),
            if (call.isDouble) ...<Widget>[
              const SizedBox(width: 2),
              Icon(
                Icons.bolt_rounded,
                size: AppSizes.iconInline,
                color: tokens.gold,
              ),
            ],
          ],
        ),
      ],
    );
    if (earned == null) {
      return Container(padding: padding, decoration: frame, child: callLine);
    }
    final bool scored = earned > 0;
    final ({String words, Color figure, Color fill}) tone = switch (grade) {
      'exact_scoreline' when call.isDouble => (
        words: l10n.historyGradeExact,
        figure: tokens.gold,
        fill: tokens.goldContainer,
      ),
      'exact_scoreline' => (
        words: l10n.historyGradeExact,
        figure: tokens.successText,
        fill: tokens.successContainer,
      ),
      'incorrect' => (
        words: l10n.historyGradeWrong,
        figure: tokens.errorText,
        fill: tokens.errorContainer,
      ),
      'correct_outcome' => (
        words: l10n.historyGradeOutcome,
        figure: scored ? tokens.successText : tokens.textPrimary,
        fill: scored ? tokens.successContainer : tokens.surfaceHigh,
      ),
      _ => (
        words: '',
        figure: scored ? tokens.successText : tokens.textPrimary,
        fill: scored ? tokens.successContainer : tokens.surfaceHigh,
      ),
    };
    return Container(
      key: Key('currentMonthFixtures.verdict.$fixtureId'),
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: AppRadius.brButton,
        color: tone.fill,
      ),
      // A Wrap, not a Row: at large text the words and the call drop under
      // the points. Beside them they were left too little width, and the
      // call's score overflowed it by 135px at text x2.
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xs,
        children: <Widget>[
          Text(
            l10n.pointsAbbreviated(earned),
            key: Key('currentMonthFixtures.points.$fixtureId'),
            style: TextStyle(
              fontSize: AppFontSize.s20,
              fontWeight: FontWeight.w800,
              color: tone.figure,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (tone.words.isNotEmpty)
                Text(
                  tone.words,
                  style: TextStyle(
                    fontSize: AppFontSize.s13,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              callLine,
            ],
          ),
        ],
      ),
    );
  }
}
