library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_stroke.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/design/app_typography.dart';
import '../../../core/error/error_presenter.dart';
import '../../../core/format/timestamps.dart';
import '../../../core/ui/score_pill.dart';
import '../../../core/ui/team_logo.dart';
import '../../../l10n/app_localizations.dart';
import '../../competition/team_identity.dart';
import '../../history/my_fixture_scores_providers.dart';
import '../../history/prediction_lookup_providers.dart';
import '../match_details_providers.dart';
import 'fixture_predictions_board_page.dart' show FixturePredictionsBoardPage;
import 'fotmob_match_card.dart' show CallStrip, RevealPredictionsButton;

/// The kinds of event the page shows; substitutions and other provider
/// notes are left out, as on Sports Mole's match page.
const Set<String> shownEventKinds = <String>{
  'goal',
  'penalty_goal',
  'own_goal',
  'missed_penalty',
  'yellow_card',
  'second_yellow',
  'red_card',
  'var_goal_cancelled',
};

/// «الجولة 8» for a provider round such as `"Regular Season - 8"`; null
/// when it carries no number.
String? roundLabel(String? round) {
  if (round == null) return null;
  final RegExpMatch? number = RegExp(r'(\d+)\s*$').firstMatch(round);
  return number == null ? null : 'الجولة ${number.group(1)}';
}

/// What follows a player's name when the mark alone does not say it.
String? eventNote(String kind) => switch (kind) {
  'penalty_goal' => '(ج)',
  'own_goal' => '(في مرماه)',
  'missed_penalty' => '(ج ضائعة)',
  'second_yellow' => '(إنذار ثانٍ)',
  'var_goal_cancelled' => '(ألغاه الفيديو)',
  _ => null,
};

/// The clock as a sort key (script 120: match time): the minute, then the
/// added time, so "45+4" comes before "46". A clock it cannot read sorts
/// last.
(int, int) minuteKey(String minute) {
  final RegExpMatch? match = RegExp(
    r'^\s*(\d+)\s*(?:\+\s*(\d+))?',
  ).firstMatch(minute);
  if (match == null) return (1000, 0);
  return (int.parse(match.group(1)!), int.tryParse(match.group(2) ?? '') ?? 0);
}

/// [events] in match time, ties kept in the provider's order: the provider
/// lists a half's added time after the substitutions at its 45th minute.
List<MatchEventDto> inMatchTime(List<MatchEventDto> events) {
  final List<int> order = List<int>.generate(events.length, (int i) => i);
  order.sort((int a, int b) {
    final (int, int) ka = minuteKey(events[a].minute);
    final (int, int) kb = minuteKey(events[b].minute);
    if (ka.$1 != kb.$1) return ka.$1.compareTo(kb.$1);
    if (ka.$2 != kb.$2) return ka.$2.compareTo(kb.$2);
    return a.compareTo(b);
  });
  return <MatchEventDto>[for (final int i in order) events[i]];
}

/// The story of a finished match, laid out like Sports Mole's match page
/// (2026-10-19): one card with the league and round, the date, the sides
/// around the final score, the half-time score, «انتهت», the ground and the
/// referee, and under them the goals and cards in match time, each on its
/// own side's half (script 120: doc). A goal the VAR ruled out shows too,
/// struck through. Opened from a finished match's card. Under the card: the
/// viewer's own call and points, and the way to everyone's predictions
/// (scr17, the owner's decision 7).
class MatchDetailsPage extends ConsumerWidget {
  const MatchDetailsPage({
    super.key,
    required this.item,
    required this.home,
    required this.away,
  });

  /// The match, with its recorded result.
  final CurrentMonthFixtureItemDto item;

  /// The home side as the card resolved it.
  final ResolvedTeamIdentity home;

  /// The away side as the card resolved it.
  final ResolvedTeamIdentity away;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String fixtureId = item.fixture.fixtureId;
    final AsyncValue<MatchDetailsDto> details = ref.watch(
      matchDetailsProvider(fixtureId),
    );
    final MatchDetailsDto? loaded = details.value;
    // In match time, whatever order the provider listed them in (script
    // 120: sorted).
    final List<MatchEventDto> shown = inMatchTime(<MatchEventDto>[
      if (loaded != null && loaded.available)
        for (final MatchEventDto event in loaded.events)
          if (shownEventKinds.contains(event.kind)) event,
    ]);
    // The reads the match card already holds; the points are the server's.
    // The strip waits for the calls, so a slow or failed read never says
    // "you did not predict".
    final AsyncValue<Map<String, FixturePredictionDto>> calls = ref.watch(
      myFixturePredictionsByFixtureProvider,
    );
    final FixturePredictionDto? call = calls.value?[fixtureId];
    final MyFixtureScoreDto? score = call == null
        ? null
        : ref.watch(
            myFixtureScoresProvider.select(
              (AsyncValue<Map<MyFixtureScoreKey, MyFixtureScoreDto>> rows) =>
                  myFixtureScoreOf(rows.value, call),
            ),
          );
    final bool graded =
        score?.grade == 'exact_scoreline' ||
        score?.grade == 'correct_outcome' ||
        score?.grade == 'incorrect';
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل المباراة')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(matchDetailsProvider(fixtureId).future),
        child: ListView(
          key: const Key('matchDetails.list'),
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            _Header(
              item: item,
              home: home,
              away: away,
              details: loaded,
              events: shown,
            ),
            const SizedBox(height: AppSpacing.md),
            if (calls.hasValue) ...<Widget>[
              CallStrip(
                fixtureId: fixtureId,
                prediction: call,
                grade: graded ? score?.grade : null,
                points: graded ? score?.points : null,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            Center(
              child: RevealPredictionsButton(
                fixtureId: fixtureId,
                matchSpoken:
                    '${home.displayName} '
                    '${AppLocalizations.of(context).versusShort} '
                    '${away.displayName}',
                onTap: () => unawaited(
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => FixturePredictionsBoardPage(
                        kickoffAt: item.fixture.kickoffAt,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            switch (details) {
              AsyncData<MatchDetailsDto>(:final value) =>
                !value.available && value.closed
                    ? const _Notice(
                        key: Key('matchDetails.none'),
                        message:
                            'لا تتوفر أحداث لهذه المباراة. تُعرض الأحداث '
                            'لمباريات الدوري الإنجليزي والديربيات الكبرى.',
                      )
                    : !value.available
                    ? const _Notice(
                        key: Key('matchDetails.notYet'),
                        message:
                            'لم تصل أحداث هذه المباراة بعد. تُجلب بعد '
                            'نهايتها بقليل، فاسحب الصفحة للأسفل لاحقاً.',
                      )
                    : shown.isEmpty
                    ? const _Notice(
                        key: Key('matchDetails.quiet'),
                        message: 'لا أهداف ولا بطاقات في هذه المباراة.',
                      )
                    : const SizedBox.shrink(),
              AsyncError<MatchDetailsDto>(:final error) => _Notice(
                key: const Key('matchDetails.error'),
                message: ErrorPresenter.messageOf(error),
                onRetry: () => ref.invalidate(matchDetailsProvider(fixtureId)),
              ),
              _ => const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// The one card of the page: the sides around the final score, the
/// half-time score, the ground, then the two columns of [events].
class _Header extends StatelessWidget {
  const _Header({
    required this.item,
    required this.home,
    required this.away,
    required this.details,
    required this.events,
  });

  final CurrentMonthFixtureItemDto item;
  final ResolvedTeamIdentity home;
  final ResolvedTeamIdentity away;
  final MatchDetailsDto? details;
  final List<MatchEventDto> events;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final SeasonFixtureCardDto fixture = item.fixture;
    final int? homeGoals = item.resultHomeGoals;
    final int? awayGoals = item.resultAwayGoals;
    final MatchDetailsDto? story = details;
    final int? htHome = story?.halfTimeHome;
    final int? htAway = story?.halfTimeAway;
    final String? round = roundLabel(story?.round);
    final String league = fixture.leagueName ?? item.competitionName;
    final String? kickoff = fixture.kickoffAt;
    final TextStyle muted = TextStyle(
      fontSize: AppFontSize.s12,
      color: tokens.textSecondary,
    );
    return Container(
      key: const Key('matchDetails.header'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: AppRadius.brCardLarge,
        border: Border.all(color: tokens.border, width: AppStroke.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            league,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontSize.s14,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
          if (round != null)
            Text(
              round,
              key: const Key('matchDetails.round'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppFontSize.s12,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
          if (kickoff != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              formatTimestamp(context, kickoff),
              textAlign: TextAlign.center,
              style: muted,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _SidesAndScore(
            home: _Side(team: home),
            away: _Side(team: away),
            score: Column(
              children: <Widget>[
                Text(
                  homeGoals != null && awayGoals != null
                      ? orientedScoreLabel(context, homeGoals, awayGoals)
                      : '-',
                  key: const Key('matchDetails.score'),
                  // Two digit runs around a neutral dash: left to the Arabic
                  // paragraph they swap places: Brighton 5-0 Crystal Palace
                  // drew Brighton's 5 under Palace's crest (2026-10-19).
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: AppFontSize.s26,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                if (htHome != null && htAway != null)
                  Row(
                    key: const Key('matchDetails.halfTime'),
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Flexible(child: Text('الشوط الأول:', style: muted)),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        orientedScoreLabel(context, htHome, htAway),
                        key: const Key('matchDetails.halfTimeScore'),
                        textDirection: TextDirection.ltr,
                        style: muted,
                      ),
                    ],
                  ),
                Text('انتهت', style: muted),
                if (story != null && story.venue != null)
                  Text(
                    story.venue!,
                    key: const Key('matchDetails.venue'),
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                // script 120: the referee, when the provider names one.
                if (story != null && story.referee != null)
                  Text(
                    'الحكم: ${story.referee!}',
                    key: const Key('matchDetails.referee'),
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
              ],
            ),
          ),
          if (events.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Divider(height: 1, color: tokens.border),
            const SizedBox(height: AppSpacing.md),
            _EventColumns(
              events: events,
              home: home,
              away: away,
              // script 120: the break between the halves carries it.
              halfTimeHome: htHome,
              halfTimeAway: htAway,
            ),
          ],
        ],
      ),
    );
  }
}

/// The two sides with the score between them; on a narrow screen or at a
/// large text size, which left no room for the score on 2026-10-19 (360px,
/// text x2), the score goes under the sides.
class _SidesAndScore extends StatelessWidget {
  const _SidesAndScore({
    required this.home,
    required this.away,
    required this.score,
  });

  final Widget home;
  final Widget away;
  final Widget score;

  /// Width, at text x1, below which the score goes under the sides.
  static const double _inlineWidth = 260;

  @override
  Widget build(BuildContext context) {
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth / scale >= _inlineWidth) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(flex: 2, child: home),
              Expanded(flex: 3, child: score),
              Expanded(flex: 2, child: away),
            ],
          );
        }
        return Column(
          key: const Key('matchDetails.stacked'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: home),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: away),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            score,
          ],
        );
      },
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({required this.team});

  final ResolvedTeamIdentity team;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      children: <Widget>[
        TeamLogo(
          displayName: team.displayName,
          crestSlug: team.crestSlug,
          crestTeamId: team.crestTeamId,
          assetPath: team.assetPath,
          brandColor: team.brandColor,
          size: 44,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          team.displayName,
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

/// The goals and cards in match time (script 120: timeline): one row per
/// event, the home side's on the right half in Arabic and the away side's on
/// the left, each line's mark towards the middle as on Sports Mole, with a
/// break at half time. When two halves do not fit (a narrow screen, a large
/// text size) the away side's list goes under the home side's, each under
/// the side's name.
class _EventColumns extends StatelessWidget {
  const _EventColumns({
    required this.events,
    required this.home,
    required this.away,
    this.halfTimeHome,
    this.halfTimeAway,
  });

  final List<MatchEventDto> events;
  final ResolvedTeamIdentity home;
  final ResolvedTeamIdentity away;
  final int? halfTimeHome;
  final int? halfTimeAway;

  /// Width, at text x1, below which the two lists go one under the other.
  static const double _sideBySideWidth = 220;

  @override
  Widget build(BuildContext context) {
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    Widget lineAt(int i) => _EventLine(
      key: Key('matchDetails.event.$i'),
      event: events[i],
      towardsMiddle: events[i].home,
    );
    List<Widget> linesOf({required bool homeSide}) => <Widget>[
      for (int i = 0; i < events.length; i++)
        if (events[i].home == homeSide) lineAt(i),
    ];
    // The first event after the 45th minute, when the first half had any.
    final int firstSecondHalf = events.indexWhere(
      (MatchEventDto e) => minuteKey(e.minute).$1 > 45,
    );
    final int breakAt = firstSecondHalf > 0 ? firstSecondHalf : -1;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth / scale >= _sideBySideWidth) {
          return Column(
            key: const Key('matchDetails.timeline'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < events.length; i++) ...<Widget>[
                if (i == breakAt)
                  _HalfTimeBreak(home: halfTimeHome, away: halfTimeAway),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: events[i].home
                          ? lineAt(i)
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: events[i].home
                          ? const SizedBox.shrink()
                          : lineAt(i),
                    ),
                  ],
                ),
              ],
            ],
          );
        }
        return Column(
          key: const Key('matchDetails.eventsStacked'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _ListTitle(name: home.displayName),
            ...linesOf(homeSide: true),
            const SizedBox(height: AppSpacing.md),
            _ListTitle(name: away.displayName),
            ...linesOf(homeSide: false),
          ],
        );
      },
    );
  }
}

/// The line between the halves: «نهاية الشوط الأول» and, when known, the
/// half-time score, home side first in the reader's direction.
class _HalfTimeBreak extends StatelessWidget {
  const _HalfTimeBreak({required this.home, required this.away});

  final int? home;
  final int? away;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final int? h = home;
    final int? a = away;
    final TextStyle style = TextStyle(
      fontSize: AppFontSize.s12,
      fontWeight: FontWeight.w700,
      color: tokens.textSecondary,
    );
    return Padding(
      key: const Key('matchDetails.halfTimeBreak'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Expanded(child: Divider(height: 1, color: tokens.border)),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            flex: 3,
            child: Text(
              'نهاية الشوط الأول',
              textAlign: TextAlign.center,
              style: style,
            ),
          ),
          if (h != null && a != null) ...<Widget>[
            const SizedBox(width: AppSpacing.xs),
            Text(
              orientedScoreLabel(context, h, a),
              textDirection: TextDirection.ltr,
              style: style,
            ),
          ],
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Divider(height: 1, color: tokens.border)),
        ],
      ),
    );
  }
}

class _ListTitle extends StatelessWidget {
  const _ListTitle({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        name,
        style: TextStyle(
          fontSize: AppFontSize.s12,
          fontWeight: FontWeight.w700,
          color: context.tokens.textSecondary,
        ),
      ),
    );
  }
}

/// One goal or card: the player, the minute and the mark, and under a
/// goal's scorer the player who made it (script 120: assist). The home
/// side's lines (on the right in Arabic) end with the mark towards the
/// middle; the away side's start with it.
class _EventLine extends StatelessWidget {
  const _EventLine({
    super.key,
    required this.event,
    required this.towardsMiddle,
  });

  final MatchEventDto event;

  /// Whether the line is packed towards the middle, mark last: the home
  /// side's.
  final bool towardsMiddle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bool cancelled = event.kind == 'var_goal_cancelled';
    final String? note = eventNote(event.kind);
    // Only a goal's: for a substitution the provider puts the player who
    // went off in the same field.
    final String? assist = event.kind == 'goal' ? event.assist : null;
    final Widget scorer = Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(
            text: event.player ?? '—',
            style: TextStyle(
              color: cancelled ? tokens.textMuted : tokens.textPrimary,
              decoration: cancelled ? TextDecoration.lineThrough : null,
            ),
          ),
          if (note != null)
            TextSpan(
              text: ' $note',
              style: TextStyle(color: tokens.textSecondary),
            ),
        ],
      ),
      textAlign: towardsMiddle ? TextAlign.end : TextAlign.start,
      // As wide as its longest line, not the whole column: a name on two
      // lines pushed its minute to the column's far edge (Juan Antonio
      // Iglesias Sanchez 69', 2026-10-19).
      textWidthBasis: TextWidthBasis.longestLine,
      style: const TextStyle(
        fontSize: AppFontSize.s13,
        fontWeight: FontWeight.w600,
      ),
    );
    final Widget name = Flexible(
      child: assist == null
          ? scorer
          : Column(
              crossAxisAlignment: towardsMiddle
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: <Widget>[
                scorer,
                Text(
                  'صناعة: $assist',
                  textAlign: towardsMiddle ? TextAlign.end : TextAlign.start,
                  style: TextStyle(
                    fontSize: AppFontSize.s12,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
    );
    final Widget minute = Text(
      "${event.minute}'",
      textDirection: TextDirection.ltr,
      style: TextStyle(
        fontSize: AppFontSize.s12,
        fontWeight: FontWeight.w700,
        color: tokens.textSecondary,
      ),
    );
    const Widget gap = SizedBox(width: AppSpacing.xs);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: towardsMiddle
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: towardsMiddle
            ? <Widget>[name, gap, minute, gap, _Mark(kind: event.kind)]
            : <Widget>[_Mark(kind: event.kind), gap, name, gap, minute],
      ),
    );
  }
}

/// A goal's ball, a card's colour, the VAR's cross.
class _Mark extends StatelessWidget {
  const _Mark({required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    Widget card(Color color) => Container(
      width: 11,
      height: 15,
      margin: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return switch (kind) {
      'yellow_card' => card(const Color(0xFFF5C518)),
      'red_card' => card(tokens.error),
      'second_yellow' => card(tokens.error),
      'var_goal_cancelled' => Icon(
        Icons.block_rounded,
        size: 18,
        color: tokens.textMuted,
      ),
      'missed_penalty' => Icon(
        Icons.close_rounded,
        size: 18,
        color: tokens.textMuted,
      ),
      'own_goal' => Icon(
        Icons.sports_soccer_rounded,
        size: 18,
        color: tokens.error,
      ),
      _ => Icon(
        Icons.sports_soccer_rounded,
        size: 18,
        color: tokens.textPrimary,
      ),
    };
  }
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Column(
        children: <Widget>[
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: AppFontSize.s13,
              color: tokens.textSecondary,
            ),
          ),
          if (onRetry != null)
            TextButton.icon(
              key: const Key('matchDetails.retry'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('إعادة المحاولة'),
            ),
        ],
      ),
    );
  }
}
