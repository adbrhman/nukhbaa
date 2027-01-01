library;

import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/analytics/screen_views.dart';
import '../../core/design/app_typography.dart';
import '../../core/design/app_spacing.dart';
import '../../core/format/timestamps.dart';
import '../../core/design/app_tokens.dart';
import '../../core/ui/team_logo.dart';
import '../../core/ui/score_pill.dart';
import '../../core/ui/app_badge.dart';
import '../../core/ui/emoji_mark.dart';
import '../../core/ui/segmented_pills.dart';
import '../../l10n/app_localizations.dart';
import '../competition/team_catalog_index.dart';
import '../competition/team_identity.dart';
import '../competition/widgets/async_list_view.dart';
import '../fixture_prediction/current_month_fixtures_providers.dart';
import '../fixture_prediction/fixture_prediction_providers.dart';
import '../fixture_prediction/widgets/live_matches_chip.dart';
import 'exact_hit_share.dart';
import 'my_fixture_scores_providers.dart';
import 'prediction_history_providers.dart';
import 'prediction_lookup_providers.dart';

/// The caller's own aggregated prediction history — every per-fixture
/// prediction they have ever submitted, across every fixture and season,
/// newest first. The retired round-scoped history (`GET /me/predictions`)
/// is no longer shown here (docs/project-context.md, "Legacy `Round`
/// predictions in `prediction_history_screen.dart`" — the app has not
/// launched yet, so there was no external history to preserve).
///
/// Each card shows the fixture's kickoff, the forecast scoreline and one
/// labelled status: the server's verdict and points
/// once [myFixtureScoresProvider] resolves a grade, otherwise where the
/// fixture stands against its kickoff (not started / live / awaiting).
///
/// A filter on top narrows the list: all, upcoming (not finished yet --
/// still ahead of kickoff or in play), or completed (kicked off and no
/// longer live). A prediction whose kickoff is unknown only appears under
/// "all", since neither of the other two can be claimed for it.
class PredictionHistoryScreen extends ConsumerStatefulWidget
    implements NamedScreen {
  const PredictionHistoryScreen({super.key});

  /// Opened from the home page since the bottom bar gave its place to the
  /// head-to-head league, so the navigator counts it (migration 0093).
  @override
  String get screenName => ScreenNames.predictions;

  @override
  ConsumerState<PredictionHistoryScreen> createState() =>
      _PredictionHistoryScreenState();
}

enum _HistoryFilter { all, upcoming, completed }

class _PredictionHistoryScreenState
    extends ConsumerState<PredictionHistoryScreen> {
  _HistoryFilter _filter = _HistoryFilter.all;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<FixturePredictionDto>> history = ref.watch(
      myFixturePredictionsProvider,
    );
    final Map<String, SeasonFixtureCardDto> fixturesById = ref.watch(
      historyFixturesByIdProvider,
    );
    final Map<String, CurrentMonthFixtureItemDto> feed = ref.watch(
      currentMonthItemsByFixtureProvider,
    );
    final bool hasAny = history.value?.isNotEmpty ?? false;
    return Scaffold(
      // Pushed from the home page since the h2h league took its tab: the
      // centred header of every pushed screen.
      appBar: AppBar(
        title: Text(l10n.myPredictions, key: const Key('history.title')),
      ),
      // The shell's bottom bar floats over the page (`extendBody`), so the
      // list must stop above it -- the same SafeArea the other tabs use.
      body: SafeArea(
        top: false,
        child: Column(
          children: <Widget>[
            Padding(
              // Clear of the app bar: at 4 the pills sat on its edge (UI-21).
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: SegmentedPills(
                keyPrefix: 'history.filter',
                labels: <String>[
                  l10n.historyFilterAll,
                  l10n.historyFilterUpcoming,
                  l10n.historyFilterCompleted,
                ],
                selectedIndex: _filter.index,
                onSelected: (index) =>
                    setState(() => _filter = _HistoryFilter.values[index]),
              ),
            ),
            Expanded(
              child: AsyncListView<FixturePredictionDto>(
                value: history.whenData(
                  (items) => _liveFirst(
                    _orderedByKickoff(
                      items.where((p) => _passes(p, fixturesById, feed)),
                      fixturesById,
                    ),
                    fixturesById,
                    feed,
                  ),
                ),
                emptyMessage: hasAny
                    ? l10n.historyFilterEmpty
                    : l10n.predictionHistoryEmpty,
                onRetry: () => ref.invalidate(myFixturePredictionsProvider),
                onRefresh: _refresh,
                spaced: true,
                itemBuilder: (context, prediction) =>
                    // One spoken node per prediction.
                    MergeSemantics(
                      child: _FixturePredictionCard(prediction: prediction),
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Pull to refresh: the tab is kept alive by the shell, so a result
  /// recorded while the app stayed open never reached this list before.
  Future<void> _refresh() async {
    ref.invalidate(currentMonthFixturesProvider);
    ref.invalidate(seasonFixturesProvider);
    ref.invalidate(myFixtureScoresProvider);
    ref.invalidate(myFixturePredictionsProvider);
    try {
      await ref.read(myFixturePredictionsProvider.future);
    } on Object {
      // A failed reload shows its error through the list itself; the pull
      // gesture still has to finish.
    }
  }

  /// The server lists by submission time, which no card shows, so the
  /// kickoffs on screen read out of order. "Upcoming" puts the next match
  /// first; the other filters put the latest kickoff first. An unknown
  /// kickoff goes last, and ties keep the server's order.
  List<FixturePredictionDto> _orderedByKickoff(
    Iterable<FixturePredictionDto> items,
    Map<String, SeasonFixtureCardDto> fixturesById,
  ) {
    final bool soonestFirst = _filter == _HistoryFilter.upcoming;
    final List<(int, DateTime?, FixturePredictionDto)> rows =
        <(int, DateTime?, FixturePredictionDto)>[
          for (final (int index, FixturePredictionDto p) in items.indexed)
            (
              index,
              DateTime.tryParse(fixturesById[p.fixtureId]?.kickoffAt ?? ''),
              p,
            ),
        ];
    rows.sort((a, b) {
      final DateTime? first = a.$2;
      final DateTime? second = b.$2;
      if (first != null && second != null) {
        final int byKickoff = soonestFirst
            ? first.compareTo(second)
            : second.compareTo(first);
        if (byKickoff != 0) return byKickoff;
      } else if (first != null || second != null) {
        return first != null ? -1 : 1;
      }
      return a.$1.compareTo(b.$1);
    });
    return <FixturePredictionDto>[for (final row in rows) row.$3];
  }

  /// A match in play leads the list, whatever the filter's own order is.
  static List<FixturePredictionDto> _liveFirst(
    List<FixturePredictionDto> ordered,
    Map<String, SeasonFixtureCardDto> fixturesById,
    Map<String, CurrentMonthFixtureItemDto> feed,
  ) {
    bool live(FixturePredictionDto p) =>
        _inPlay(feed[p.fixtureId], fixturesById[p.fixtureId]?.kickoffAt);
    return <FixturePredictionDto>[
      ...ordered.where(live),
      ...ordered.where((p) => !live(p)),
    ];
  }

  bool _passes(
    FixturePredictionDto prediction,
    Map<String, SeasonFixtureCardDto> fixturesById,
    Map<String, CurrentMonthFixtureItemDto> feed,
  ) {
    if (_filter == _HistoryFilter.all) return true;
    final String? kickoffAt = fixturesById[prediction.fixtureId]?.kickoffAt;
    final DateTime? kickoff = kickoffAt == null
        ? null
        : DateTime.tryParse(kickoffAt)?.toUtc();
    if (kickoff == null) return false;
    final bool finished =
        !DateTime.now().toUtc().isBefore(kickoff) &&
        !_inPlay(feed[prediction.fixtureId], kickoffAt);
    return _filter == _HistoryFilter.completed ? finished : !finished;
  }
}

/// A single historical per-fixture forecast (Axiom 4 Amendment).
///
/// Team names and the kickoff come from [historyFixturesByIdProvider]: the
/// current-month feed, then the prediction's own season for a fixture of an
/// earlier month. A still-loading read falls back to the bare call and no
/// kickoff line rather than a broken card.
///
/// The only time on the card is the labelled kickoff (the submission time
/// left it, the owner's decision 6). The verdict and points come from
/// [myFixtureScoresProvider]
/// (server-computed; the client derives no point). No row yet, a
/// still-loading read, or any read error all degrade the same way: no
/// verdict, only the kickoff-relative status.
class _FixturePredictionCard extends ConsumerWidget {
  const _FixturePredictionCard({required this.prediction});
  final FixturePredictionDto prediction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Team names and kickoff: the current-month feed first, then the
    // prediction's own season for a fixture outside it (see
    // historyFixturesByIdProvider). Read BEFORE the scores below, which
    // depend on the kickoff.
    final SeasonFixtureCardDto? fixture = ref.watch(
      historyFixturesByIdProvider.select(
        (Map<String, SeasonFixtureCardDto> byId) => byId[prediction.fixtureId],
      ),
    );
    final String? kickoffAt = fixture?.kickoffAt;
    // PERF: every row reads the caller's points from one shared read
    // (myFixtureScoresProvider, script 75); it used to be one scores request
    // per visible row over the whole history. A fixture whose kickoff is
    // still ahead cannot carry a grade, so it does not watch it. An unknown
    // kickoff (a fixture outside the current month) still does: "unknown"
    // is not "not yet".
    final MyFixtureScoreDto? myScore = _kickoffAhead(kickoffAt)
        ? null
        : myFixtureScoreOf(
            ref.watch(myFixtureScoresProvider).value,
            prediction,
          );
    final String? grade = myScore?.grade;
    final int? points = myScore?.points;

    final int? resultHome = myScore?.resultHomeGoals;
    final int? resultAway = myScore?.resultAwayGoals;
    final bool finished = resultHome != null && resultAway != null;
    final CurrentMonthFixtureItemDto? item = ref.watch(
      currentMonthItemsByFixtureProvider.select(
        (byId) => byId[prediction.fixtureId],
      ),
    );
    final bool inPlay = !finished && _inPlay(item, kickoffAt);
    final int? liveHome = inPlay ? item?.liveHomeGoals : null;
    final int? liveAway = inPlay ? item?.liveAwayGoals : null;
    final bool showLive = liveHome != null && liveAway != null;
    // A score line (final or running) says where the match stands; the first
    // line then keeps the kickoff alone.
    final AppBadge? status = finished || showLive
        ? null
        : _statusBadge(
            l10n,
            grade: grade,
            points: points,
            kickoffAt: kickoffAt,
            inPlay: inPlay,
          );
    final TextStyle? metaStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: tokens.textSecondary);

    return Card(
      key: Key('history.item.${prediction.id}'),
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Reading order: when it kicks off and how it went (the verdict,
            // with its points) on the first line, the call itself below.
            if (kickoffAt != null || status != null) ...<Widget>[
              // A Wrap, not a Row: at large text the status badge moves under
              // the kickoff instead of overflowing beside it (UI-36).
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  if (kickoffAt != null)
                    Text(
                      l10n.historyKickoffAt(
                        formatDayAndTime(context, kickoffAt),
                      ),
                      key: Key('history.kickoffAt.${prediction.id}'),
                      style: metaStyle?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ?status,
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: _ScoreLine(
                key: Key(
                  'history.score.${prediction.id}.${prediction.fixtureId}',
                ),
                score: FixtureScoreDto(
                  fixtureId: prediction.fixtureId,
                  homeGoals: prediction.homeGoals,
                  awayGoals: prediction.awayGoals,
                  isDouble: prediction.isDouble,
                ),
                fixture: fixture,
              ),
            ),
            if (showLive) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              _LiveLine(
                key: Key('history.live.${prediction.id}'),
                home: liveHome,
                away: liveAway,
              ),
            ],
            if (finished) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              _FinalLine(
                key: Key('history.final.${prediction.id}'),
                home: resultHome,
                away: resultAway,
                points: points,
                isDouble: prediction.isDouble,
              ),
              // A call that earned points can be shared as a picture card.
              if ((points ?? 0) > 0)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: ShareHitButton(
                    key: Key('history.shareHit.${prediction.id}'),
                    hit: ExactHit(
                      prediction: prediction,
                      fixture: fixture,
                      resultHome: resultHome,
                      resultAway: resultAway,
                      points: points ?? 0,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// Whether [kickoffAt] is a parseable instant still in the future. An
  /// absent or unparseable kickoff is deliberately NOT "ahead": the row
  /// then behaves exactly as it did before this gate existed.
  static bool _kickoffAhead(String? kickoffAt) {
    if (kickoffAt == null) return false;
    final DateTime? parsed = DateTime.tryParse(kickoffAt)?.toUtc();
    if (parsed == null) return false;
    return parsed.isAfter(DateTime.now().toUtc());
  }

  /// The card's single status, most specific first: the server's verdict
  /// with its own points once graded; otherwise where the fixture stands
  /// against its kickoff. "Live" is the same time estimate the matches
  /// screen uses ([isFixtureLive]) -- the feed carries no status field.
  /// `null` when neither a grade nor a kickoff is known.
  static AppBadge? _statusBadge(
    AppLocalizations l10n, {
    required String? grade,
    required int? points,
    required String? kickoffAt,
    required bool inPlay,
  }) {
    final String? pointsText = points == null
        ? null
        : l10n.pointsAbbreviated(points);
    String withPoints(String label) =>
        pointsText == null ? label : '$label · $pointsText';
    switch (grade) {
      case 'exact_scoreline':
        return AppBadge(
          label: withPoints(l10n.historyGradeExact),
          tone: AppBadgeTone.success,
          icon: Icons.check_circle_rounded,
        );
      case 'correct_outcome':
        return AppBadge(
          label: withPoints(l10n.historyGradeOutcome),
          tone: (points ?? 0) > 0 ? AppBadgeTone.success : AppBadgeTone.muted,
        );
      case 'incorrect':
        return AppBadge(
          label: withPoints(l10n.historyGradeWrong),
          tone: AppBadgeTone.danger,
          icon: Icons.cancel_rounded,
        );
      case 'missed':
        return AppBadge(
          label: l10n.historyGradeMissed,
          tone: AppBadgeTone.muted,
        );
    }
    final DateTime? kickoff = kickoffAt == null
        ? null
        : DateTime.tryParse(kickoffAt)?.toUtc();
    if (kickoff == null) return null;
    if (DateTime.now().toUtc().isBefore(kickoff)) {
      return AppBadge(
        label: l10n.historyStatusUpcoming,
        icon: Icons.schedule_rounded,
      );
    }
    if (inPlay) {
      return AppBadge(
        label: l10n.fixturesLiveLabel,
        tone: AppBadgeTone.danger,
        icon: Icons.circle,
      );
    }
    return AppBadge(
      label: l10n.predictionPendingResultLabel,
      tone: AppBadgeTone.muted,
      icon: Icons.lock_outline,
    );
  }
}

/// Whether the match is in play: inside the same time window as the matches
/// screen, unless the feed already says it ended.
bool _inPlay(CurrentMonthFixtureItemDto? item, String? kickoffAt) {
  if (item != null) {
    if (item.liveFinished ?? false) return false;
    if (item.resultHomeGoals != null && item.resultAwayGoals != null) {
      return false;
    }
  }
  return isFixtureLive(kickoffAt);
}

/// The running score under a prediction, laid out as the final line is.
class _LiveLine extends StatelessWidget {
  const _LiveLine({required this.home, required this.away, super.key});

  final int home;
  final int away;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            AppLocalizations.of(context).fixturesLiveLabel,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.errorText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: ScorePill(home: home, away: away),
        ),
        const Spacer(),
      ],
    );
  }
}

/// One fixture's scoreline: "[crest] Home  2 - 1  Away [crest]", with a
/// small "double" badge under the pill when this was the day's double.
/// Falls back to the call alone, centred (no names, no crests), when
/// [fixture] is `null` --
/// the resolved read hasn't returned this fixture yet, or it is no longer
/// linked to the season. The verdict no longer sits here as a bare glyph
/// (it rendered as an unexplained "x"); it is the card's labelled status.
class _ScoreLine extends StatelessWidget {
  const _ScoreLine({required this.score, required this.fixture, super.key});

  final FixtureScoreDto score;
  final SeasonFixtureCardDto? fixture;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final SeasonFixtureCardDto? f = fixture;
    final bool hasNames =
        (f?.homeTeam?.isNotEmpty ?? false) &&
        (f?.awayTeam?.isNotEmpty ?? false);

    final Widget call = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Named and framed: the two boxes of a finished match looked alike.
        Text(
          l10n.matchCardYourCall,
          key: const Key('history.yourCall'),
          style: TextStyle(
            color: context.tokens.textSecondary,
            fontSize: AppFontSize.s12,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        ScorePill(
          home: score.homeGoals,
          away: score.awayGoals,
          highlighted: true,
        ),
        if (score.isDouble)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: AppBadge(
              label: l10n.predictionDoubleLabel,
              tone: AppBadgeTone.gold,
              icon: Icons.bolt_rounded,
            ),
          ),
      ],
    );

    // Names not known: the call alone, never the raw fixture id, which
    // read to the player as a code.
    if (!hasNames) return Center(child: call);

    return Row(
      children: <Widget>[
        Expanded(
          child: _TeamMini(
            name: f!.homeTeam,
            teamId: f.homeTeamId,
            alignEnd: false,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: call,
        ),
        Expanded(
          child: _TeamMini(
            name: f.awayTeam,
            teamId: f.awayTeamId,
            alignEnd: true,
          ),
        ),
      ],
    );
  }
}

/// The line under a finished prediction, as the player asked for it:
/// "انتهت" under the home side, the recorded final score under the call,
/// and the verdict with the points scoring gave -- ❌ for none, ✅ for
/// points, 🔥 for a double that scored. The points are the server's own
/// (`myFixtureScoresProvider`); nothing here works a score out.
class _FinalLine extends StatelessWidget {
  const _FinalLine({
    required this.home,
    required this.away,
    required this.points,
    required this.isDouble,
    super.key,
  });

  final int home;
  final int away;

  /// Null while the result is recorded but not scored yet.
  final int? points;
  final bool isDouble;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final int? scored = points;
    final String mark = scored == null
        ? ''
        : (scored == 0 ? '❌' : (isDouble ? '🔥' : '✅'));
    final String verdict = scored == null
        ? ''
        : '$mark ${l10n.boardPoints(scored)}';
    final TextStyle? style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: tokens.textSecondary,
      fontWeight: FontWeight.w700,
    );
    final TextStyle? verdictStyle = style?.copyWith(
      color: scored == null
          ? null
          : (scored > 0 ? tokens.successText : tokens.errorText),
    );
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            l10n.historyFinished,
            textAlign: TextAlign.start,
            style: style,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: ScorePill(home: home, away: away),
        ),
        Expanded(
          // On the web the mark is an icon: the emoji font may never arrive
          // there (audit L-53).
          child: kIsWeb && scored != null
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    EmojiMark(mark, style: verdictStyle),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        l10n.boardPoints(scored),
                        key: const Key('history.final.verdict'),
                        style: verdictStyle,
                      ),
                    ),
                  ],
                )
              : Text(
                  verdict,
                  key: const Key('history.final.verdict'),
                  textAlign: TextAlign.end,
                  style: verdictStyle,
                ),
        ),
      ],
    );
  }
}

/// A compact crest + display name for one side of a score line.
class _TeamMini extends ConsumerWidget {
  const _TeamMini({
    required this.name,
    required this.teamId,
    required this.alignEnd,
  });

  final String? name;

  /// The fixture's team id: the crest the owner uploaded for that team is
  /// found by it, as on the home page.
  final String? teamId;
  final bool alignEnd;

  static const double _crestSize = 22;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    // The same resolution as the home page: the team's id first, then the
    // name for an older fixture that carries none.
    final ResolvedTeamIdentity identity = resolveTeamIdentity(
      catalog: null,
      catalogById: ref.watch(teamCatalogByIdProvider),
      teamId: teamId,
      teamName: name,
    );
    final String display = identity.displayName;
    final Widget crest = TeamLogo(
      displayName: display,
      crestSlug: identity.crestSlug,
      crestTeamId: identity.crestTeamId,
      assetPath: identity.assetPath,
      brandColor: identity.brandColor,
      size: _crestSize,
    );
    final Text label = Text(
      display,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: alignEnd ? TextAlign.end : TextAlign.start,
      style: TextStyle(color: tokens.textPrimary, fontSize: AppFontSize.s13),
    );

    final List<Widget> children = alignEnd
        ? <Widget>[Expanded(child: label), const SizedBox(width: 6), crest]
        : <Widget>[crest, const SizedBox(width: 6), Expanded(child: label)];

    return Row(children: children);
  }
}
