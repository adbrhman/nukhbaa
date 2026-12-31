/// Everyone's predictions for one day, as a table (decided 2026-09-28):
/// one row per player, one column per match of that day that has already
/// kicked off, each cell the player's predicted score with its verdict.
///
/// Visibility is the server's: the whole day is one read,
/// `GET /seasons/{id}/predictions-board?fixtures=` (2026-10-11, instead
/// of three requests per match), which passes every match through the
/// same kickoff gate as `GET .../fixtures/{fixtureId}/predictions`; only
/// started matches are asked for at all. The verdict comes from the
/// server's scores in that read; nothing is graded here. A column that
/// could not be read shows a red mark that says why and, tapped, asks
/// again.
///
/// Marks: points earned -> ✅ (⚡🔥 on a double); graded with no points ->
/// ❌; not graded yet -> no mark (⚡ alone on a double).
///
/// Tapping a prediction opens its reactions (migration 0094): anyone
/// else's can be reacted to; the viewer's own shows what it received.
/// Until the viewer's first reaction of the day, another player's prediction
/// with none yet carries a faint reaction icon and a line above the table
/// says so (the owner's decision 8).
///
/// Admins also see each match's hero of the day (decided 2026-10-07): the
/// one player who alone called its exact score, named above the table and
/// marked in the cell, with a card to share from that prediction. The hero
/// himself sees his own, and on a double it is the special hero of the day
/// (2026-10-24). Admins also see each match's doubles that paid, with a card
/// to share (`double_hits_card.dart`); a player sees his own double that
/// paid, unless he is that match's hero (2026-11-02). Admins also see the
/// day's three most points, with
/// a card to share (`day_top_three_card.dart`, 2026-10-25).
///
/// The hint and those cards scroll away with the table, whose match headers
/// stay pinned on top while the players scroll under them; more than
/// [_cardsShownOpen] cards fold into one line that opens them (batch 157).
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/screen_views.dart';
import '../../../core/design/app_motion.dart';
import '../../../core/design/app_radius.dart';
import '../../../core/design/app_sizes.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/design/app_typography.dart';
import '../../../core/time/riyadh_day_turnover.dart';
import '../../../core/ui/emoji_mark.dart';
import '../../../l10n/app_localizations.dart';
import '../../competition/team_catalog_index.dart';
import '../../competition/team_identity.dart';
import '../../history/prediction_lookup_providers.dart';
import '../../leaderboards/leaderboards_providers.dart';
import '../../moderation/blocked_players.dart';
import '../current_month_fixtures_providers.dart';
import '../prediction_reactions_providers.dart';
import '../predictions_board_providers.dart';
import '../../auth/session_controller.dart';
import '../../auth/session_state.dart';
import 'day_hero_card.dart';
import 'day_top_three_card.dart';
import 'double_hits_card.dart';
import 'fixtures_date_bar.dart';
import 'prediction_reaction_sheet.dart';

part 'fixture_predictions_board_cells.dart';
part 'fixture_predictions_board_grid.dart';
part 'fixture_predictions_board_notices.dart';

const double _nameWidth = 128;
const double _cellWidth = 116;
const double _headerHeight = 64;

/// A full 48 dp: each prediction cell is a button (it opens the
/// reactions), and 46 was under the touch target (Accessibility Scanner,
/// 2026-10-28; script 170).
const double _rowHeight = 48;

/// Up to this many cards of the day show as they are; more fold into one
/// line (batch 157): eleven cards used to leave the table a third of the
/// screen.
const int _cardsShownOpen = 3;

/// The table for the device-local day of [kickoffAt] (the day of the card
/// the viewer came from).
class FixturePredictionsBoardPage extends ConsumerStatefulWidget
    implements NamedScreen {
  @override
  String get screenName => ScreenNames.predictionsBoard;

  /// Creates the page for the day of [kickoffAt] (ISO-8601).
  const FixturePredictionsBoardPage({required this.kickoffAt, super.key});

  /// Kickoff of the card that opened the page; only its local day is used.
  final String? kickoffAt;

  @override
  ConsumerState<FixturePredictionsBoardPage> createState() =>
      _FixturePredictionsBoardPageState();
}

/// One column: a started match of the day.
final class _Column {
  const _Column({
    required this.fixture,
    required this.homeName,
    required this.awayName,
    required this.resultHomeGoals,
    required this.resultAwayGoals,
    required this.predictions,
    required this.scores,
    required this.loading,
    required this.failed,
    required this.errorText,
    required this.reactions,
    required this.onRetry,
    required this.onTouch,
  });

  final SeasonFixtureCardDto fixture;
  final String homeName;
  final String awayName;

  /// The recorded result from the feed; null until one is recorded.
  final int? resultHomeGoals;
  final int? resultAwayGoals;
  final Map<String, FixturePredictionDto> predictions;
  final Map<String, ParticipantFixtureScoreDto> scores;
  final bool loading;
  final bool failed;

  /// Why the column could not be read, in Arabic; null unless [failed].
  final String? errorText;

  /// The reactions each prediction received (migration 0094); null
  /// until read, or when the read failed.
  final PredictionReactionsDto? reactions;

  /// Reads the day's board again (the red mark's tap).
  final VoidCallback onRetry;

  /// A prediction of this match was tapped: its reactions follow the
  /// sheet's live read from now on.
  final VoidCallback onTouch;
}

/// One row: a player who predicted at least one of the day's started matches.
final class _Player {
  _Player(this.participantId, this.name, {String? realName})
    : realName = realName ?? name;

  final String participantId;

  /// What is shown: the player's name, or the label of a blocked player.
  final String name;

  /// The player's own name, for the report / block menu.
  final String realName;
  bool isMine = false;
  int points = 0;
}

class _FixturePredictionsBoardPageState
    extends ConsumerState<FixturePredictionsBoardPage> {
  String _query = '';

  /// Matches with a tapped prediction (see [_Column.onTouch]).
  final Set<String> _touched = <String>{};

  DateTime? get _day {
    final DateTime? kickoff = DateTime.tryParse(widget.kickoffAt ?? '');
    return kickoff == null ? null : RiyadhDayTurnover.dayKeyOf(kickoff);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final DateTime now = DateTime.now().toUtc();
    final DateTime? day = _day;

    final List<CurrentMonthFixtureItemDto> feed =
        ref.watch(currentMonthFixturesProvider).value ??
        const <CurrentMonthFixtureItemDto>[];
    final List<SeasonFixtureCardDto> started = <SeasonFixtureCardDto>[
      for (final CurrentMonthFixtureItemDto item in feed)
        if (_startedOnDay(item.fixture, day, now)) item.fixture,
    ]..sort((a, b) => (a.kickoffAt ?? '').compareTo(b.kickoffAt ?? ''));

    final Map<String, TeamDto>? catalogById = ref.watch(
      teamCatalogByIdProvider,
    );
    final Set<String> myParticipantIds = <String>{
      for (final FixturePredictionDto p
          in (ref.watch(myFixturePredictionsByFixtureProvider).value ??
                  const <String, FixturePredictionDto>{})
              .values)
        p.participantId,
    };

    // The whole day in one read per season (2026-10-11): the board used to
    // ask three routes per started match, 63 for a day of 21.
    final Map<String, PredictionsBoardKey> boardKeys = predictionsBoardKeys(
      started,
    );
    // The recorded results, shown in the column headers.
    final Map<String, CurrentMonthFixtureItemDto> itemsById =
        <String, CurrentMonthFixtureItemDto>{
          for (final CurrentMonthFixtureItemDto item in feed)
            item.fixture.fixtureId: item,
        };
    final List<_Column> columns = <_Column>[];
    for (final SeasonFixtureCardDto fixture in started) {
      final PredictionsBoardKey? key =
          boardKeys['${fixture.seasonId}/${fixture.fixtureId}'];
      if (key == null) continue;
      final AsyncValue<PredictionsBoardDto> board = ref.watch(
        predictionsBoardProvider(key),
      );
      final PredictionsBoardColumnDto? served = board.value?.of(
        fixture.fixtureId,
      );
      final bool refused = served?.errorCode != null;
      final bool loading = board.isLoading && (!board.hasValue || refused);
      final bool failed =
          !loading &&
          ((board.hasError && !board.hasValue) ||
              refused ||
              (board.hasValue && served == null));
      // Once a prediction of this match is tapped, its reactions are the
      // sheet's own live read, so a new reaction shows at once.
      final PredictionReactionsDto? reactions =
          _touched.contains(fixture.fixtureId)
          ? ref
                    .watch(
                      predictionReactionsProvider((
                        seasonId: fixture.seasonId,
                        fixtureId: fixture.fixtureId,
                      )),
                    )
                    .value ??
                served?.reactions
          : served?.reactions;
      columns.add(
        _Column(
          fixture: fixture,
          homeName: resolveTeamIdentity(
            catalog: null,
            catalogById: catalogById,
            teamId: fixture.homeTeamId,
            teamName: fixture.homeTeam,
          ).displayName,
          awayName: resolveTeamIdentity(
            catalog: null,
            catalogById: catalogById,
            teamId: fixture.awayTeamId,
            teamName: fixture.awayTeam,
          ).displayName,
          resultHomeGoals: itemsById[fixture.fixtureId]?.resultHomeGoals,
          resultAwayGoals: itemsById[fixture.fixtureId]?.resultAwayGoals,
          predictions: <String, FixturePredictionDto>{
            for (final FixturePredictionDto p
                in served?.predictions ?? const <FixturePredictionDto>[])
              p.participantId: p,
          },
          scores: <String, ParticipantFixtureScoreDto>{
            for (final ParticipantFixtureScoreDto s
                in served?.scores?.scores ??
                    const <ParticipantFixtureScoreDto>[])
              s.participantId: s,
          },
          loading: loading,
          failed: failed,
          errorText: failed
              ? predictionsBoardErrorText(
                  board.hasValue ? null : board.error,
                  served?.errorCode,
                )
              : null,
          reactions: reactions,
          onRetry: () => ref.invalidate(predictionsBoardProvider(key)),
          onTouch: () {
            if (!_touched.contains(fixture.fixtureId)) {
              setState(() => _touched.add(fixture.fixtureId));
            }
          },
        ),
      );
    }

    final Map<String, String> blockedPlayers = ref.watch(
      blockedPlayersProvider,
    );
    final Map<String, _Player> byId = <String, _Player>{};
    for (final _Column column in columns) {
      for (final FixturePredictionDto p in column.predictions.values) {
        final _Player player = byId.putIfAbsent(p.participantId, () {
          final String real = p.displayName.isEmpty
              ? l10n.fixturePredictionsUnnamed
              : p.displayName;
          return _Player(
            p.participantId,
            blockedPlayers.containsKey(blockKeyOf(real))
                ? blockedPlayerLabel
                : real,
            realName: real,
          );
        });
        player.isMine = myParticipantIds.contains(p.participantId);
        player.points += column.scores[p.participantId]?.points ?? 0;
      }
    }
    final List<_Player> players =
        byId.values
            .where(
              (p) => _query.isEmpty || p.name.toLowerCase().contains(_query),
            )
            .toList()
          ..sort((a, b) {
            // The viewer first, then the most points today, then by name.
            if (a.isMine != b.isMine) return a.isMine ? -1 : 1;
            final int byPoints = b.points.compareTo(a.points);
            if (byPoints != 0) return byPoints;
            return a.name.compareTo(b.name);
          });

    // The one player who alone called a match's exact score, by the
    // server's grade, is that match's hero of the day: admins see every
    // hero, a player only his own (2026-10-24).
    final SessionState? session = ref.watch(sessionControllerProvider).value;
    final bool isAdmin =
        session is SessionAuthenticated && session.user.role == 'admin';
    final Map<String, DayHero> heroes = <String, DayHero>{};
    final Map<String, DoubleHits> doubles = <String, DoubleHits>{};
    for (final _Column column in columns) {
      final String? heroId = soloExactParticipant(column.scores.values);
      final FixturePredictionDto? call = heroId == null
          ? null
          : column.predictions[heroId];
      if (call != null &&
          (isAdmin || myParticipantIds.contains(call.participantId))) {
        heroes[column.fixture.fixtureId] = DayHero(
          fixtureId: column.fixture.fixtureId,
          participantId: call.participantId,
          playerName: call.displayName.isEmpty
              ? l10n.fixturePredictionsUnnamed
              : call.displayName,
          home: resolveTeamIdentity(
            catalog: null,
            catalogById: catalogById,
            teamId: column.fixture.homeTeamId,
            teamName: column.fixture.homeTeam,
          ),
          away: resolveTeamIdentity(
            catalog: null,
            catalogById: catalogById,
            teamId: column.fixture.awayTeamId,
            teamName: column.fixture.awayTeam,
          ),
          homeGoals: call.homeGoals,
          awayGoals: call.awayGoals,
          leagueName: column.fixture.leagueName,
          isDouble: call.isDouble,
          points: column.scores[call.participantId]?.points,
        );
      }
      // The match's doubles that paid: every one for an admin, a player
      // only his own (2026-11-02), unless he is already that match's hero,
      // whose card carries the double.
      if (!isAdmin && heroes.containsKey(column.fixture.fixtureId)) continue;
      final List<DoubleHit> hits = doubleHitsOf(
        predictions: column.predictions.values.where(
          (p) => isAdmin || myParticipantIds.contains(p.participantId),
        ),
        scores: column.scores,
        unnamed: l10n.fixturePredictionsUnnamed,
      );
      if (hits.isEmpty) continue;
      doubles[column.fixture.fixtureId] = DoubleHits(
        fixtureId: column.fixture.fixtureId,
        home: resolveTeamIdentity(
          catalog: null,
          catalogById: catalogById,
          teamId: column.fixture.homeTeamId,
          teamName: column.fixture.homeTeam,
        ),
        away: resolveTeamIdentity(
          catalog: null,
          catalogById: catalogById,
          teamId: column.fixture.awayTeamId,
          teamName: column.fixture.awayTeam,
        ),
        hits: hits,
        leagueName: column.fixture.leagueName,
      );
    }

    // Admins only: the day's three most points, from the same server board
    // as the leaderboard's "today" tab (2026-10-25), read only for them.
    final DayTopThree? topThree = isAdmin && day != null && started.isNotEmpty
        ? dayTopThreeOf(
            ref
                .watch(
                  dayFixtureLeaderboardProvider((
                    seasonId: started.first.seasonId,
                    day: day,
                  )),
                )
                .value,
            day: day,
            unnamed: l10n.fixturePredictionsUnnamed,
          )
        : null;

    // Until the viewer gives a first reaction on this day's matches, a line
    // says the predictions can be reacted to. Read from the server's own
    // tallies, so nothing is kept on the device; unknown while any read is
    // pending or failed, and then not shown.
    final bool showReactHint =
        byId.values.any((p) => !p.isMine) &&
        columns.every((c) => c.reactions != null) &&
        !columns.any((c) => c.reactions!.reactions.any((t) => t.mine != null));

    // The day's cards: the top three, the heroes, then the doubles that
    // paid, most players first (kickoff order between equals).
    final List<DoubleHits> paid = doubles.values.toList();
    final List<DoubleHits> paidMostFirst = <DoubleHits>[...paid]
      ..sort((a, b) {
        final int byHits = b.hits.length.compareTo(a.hits.length);
        if (byHits != 0) return byHits;
        return paid.indexOf(a).compareTo(paid.indexOf(b));
      });
    final List<Widget> cards = <Widget>[
      if (topThree != null) DayTopThreeBanner(top: topThree),
      for (final DayHero hero in heroes.values)
        DayHeroBanner(
          hero: hero,
          isMine: myParticipantIds.contains(hero.participantId),
        ),
      for (final DoubleHits match in paidMostFirst)
        DoubleHitsBanner(doubles: match, isMine: !isAdmin),
    ];
    final String cardsSummary = <String>[
      if (topThree != null) 'الأكثر نقاطاً',
      if (heroes.isNotEmpty) 'أبطال اليوم ${heroes.length}',
      if (doubles.isNotEmpty) 'مضاعفات ناجحة ${doubles.length}',
    ].join(' · ');

    // What fills the space under the cards when there is no table to show.
    final Widget? message = columns.isEmpty
        ? _Message(
            key: const Key('fixturePredictions.noStarted'),
            text: l10n.fixturePredictionsNoStarted,
          )
        // A read that failed is said, with a retry: it used to read
        // as "no predictions yet" (batch 156).
        : byId.isEmpty &&
              columns.every((c) => !c.loading) &&
              columns.any((c) => c.failed)
        ? _FailedRead(
            key: const Key('fixturePredictions.failed'),
            text:
                columns.firstWhere((c) => c.failed).errorText ??
                'تعذّر تحميل التوقعات.',
            onRetry: () {
              for (final _Column column in columns) {
                if (column.failed) column.onRetry();
              }
            },
          )
        : byId.isEmpty && columns.every((c) => !c.loading)
        ? _Message(
            key: const Key('fixturePredictions.empty'),
            text: l10n.fixturePredictionsEmpty,
          )
        : players.isEmpty && byId.isNotEmpty
        ? _Message(
            key: const Key('fixturePredictions.noMatch'),
            text: l10n.fixturePredictionsNoMatch,
          )
        : null;

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: tokens.background,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text(l10n.fixturePredictionsTitle),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: TextField(
              key: const Key('fixturePredictions.search'),
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
              decoration: InputDecoration(
                isDense: true,
                hintText: l10n.fixturePredictionsSearchHint,
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: AppSizes.iconMd,
                ),
                border: const OutlineInputBorder(
                  borderRadius: AppRadius.brButton,
                ),
              ),
            ),
          ),
          Expanded(
            // The hint and the cards scroll away with the table; its match
            // headers stay pinned on top (batch 157).
            child: CustomScrollView(
              key: const Key('fixturePredictions.scroll'),
              slivers: <Widget>[
                if (showReactHint)
                  SliverToBoxAdapter(
                    child: Padding(
                      key: const Key('fixturePredictions.reactHint'),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.add_reaction_outlined,
                            size: AppSizes.iconXs,
                            color: tokens.primaryText,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Expanded(
                            child: Text(
                              'اضغط على توقع أي لاعب لتتفاعل معه.',
                              style: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: AppFontSize.s12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (cards.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _DayCards(cards: cards, summary: cardsSummary),
                  ),
                if (message != null)
                  SliverFillRemaining(hasScrollBody: false, child: message)
                else
                  _Board(
                    columns: columns,
                    players: players,
                    heroes: heroes,
                    invites: showReactHint,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static bool _startedOnDay(
    SeasonFixtureCardDto fixture,
    DateTime? day,
    DateTime nowUtc,
  ) {
    final DateTime? kickoff = DateTime.tryParse(fixture.kickoffAt ?? '');
    if (kickoff == null || day == null) return false;
    return !kickoff.toUtc().isAfter(nowUtc) &&
        isSameFixtureDay(RiyadhDayTurnover.dayKeyOf(kickoff), day);
  }
}
