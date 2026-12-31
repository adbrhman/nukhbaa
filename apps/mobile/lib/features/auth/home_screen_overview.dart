// The month standing, the overview card and the section header (imp05d),
// moved as they were.
part of 'home_screen.dart';

/// Where the viewer stands on the month's board (script 161): the same
/// read as the leaderboard tab's month view (`fixtureLeaderboardProvider`
/// for the month that holds now), found by the viewer's participant id.
/// Null until it is known, or when the viewer has no line on it yet.
final class _MonthStanding {
  const _MonthStanding({
    required this.rank,
    required this.points,
    required this.players,
    required this.leads,
    this.nextPoints,
    this.nextRank,
  });

  /// The viewer's rank (competition ranking: tied totals share it).
  final int rank;

  /// The viewer's points this month.
  final int points;

  /// Lines on the month's board.
  final int players;

  /// The viewer holds rank 1, alone or tied.
  final bool leads;

  /// Points to the nearest higher total, and the rank it holds.
  final int? nextPoints;
  final int? nextRank;

  static _MonthStanding? read(
    WidgetRef ref, {
    required List<ActiveSeasonDto>? seasons,
    required List<CurrentMonthFixtureItemDto>? fixtures,
  }) {
    if (seasons == null || fixtures == null) return null;
    final Set<String> withFixtures = <String>{
      for (final CurrentMonthFixtureItemDto item in fixtures)
        item.fixture.seasonId,
    };
    final List<ActiveSeasonDto> visible = <ActiveSeasonDto>[
      for (final ActiveSeasonDto season in seasons)
        if (withFixtures.contains(season.seasonId)) season,
    ];
    if (visible.isEmpty) return null;
    final ActiveSeasonDto season = _currentSeasonOf(visible);
    String? me;
    for (final FixturePredictionDto prediction
        in ref.watch(myFixturePredictionsProvider).value ??
            const <FixturePredictionDto>[]) {
      if (prediction.seasonId == season.seasonId) {
        me = prediction.participantId;
        break;
      }
    }
    if (me == null) return null;
    final List<FixtureLeaderboardEntryDto>? entries = ref
        .watch(fixtureLeaderboardProvider(season.seasonId))
        .value
        ?.entries;
    if (entries == null || entries.isEmpty) return null;
    FixtureLeaderboardEntryDto? mine;
    for (final FixtureLeaderboardEntryDto entry in entries) {
      if (entry.participantId == me) {
        mine = entry;
        break;
      }
    }
    final FixtureLeaderboardEntryDto? viewer = mine;
    if (viewer == null) return null;
    FixtureLeaderboardEntryDto? above;
    for (final FixtureLeaderboardEntryDto entry in entries) {
      if (entry.totalPoints > viewer.totalPoints &&
          (above == null || entry.totalPoints < above.totalPoints)) {
        above = entry;
      }
    }
    return _MonthStanding(
      rank: viewer.rank,
      points: viewer.totalPoints,
      players: entries.length,
      leads: viewer.rank == 1,
      nextPoints: above == null ? null : above.totalPoints - viewer.totalPoints,
      nextRank: above?.rank,
    );
  }

  /// The season whose window holds now, else the first one: the month the
  /// leaderboard tab opens on.
  static ActiveSeasonDto _currentSeasonOf(List<ActiveSeasonDto> seasons) {
    final DateTime now = DateTime.now().toUtc();
    for (final ActiveSeasonDto season in seasons) {
      final DateTime? start = DateTime.tryParse(season.startAt)?.toUtc();
      final DateTime? end = DateTime.tryParse(season.endAt)?.toUtc();
      if (start != null &&
          end != null &&
          !now.isBefore(start) &&
          now.isBefore(end)) {
        return season;
      }
    }
    return seasons.first;
  }
}

/// The month at a glance. Once the viewer has a line on the month's board
/// it leads with where he stands -- his place, his points and the next
/// step up -- and opens the leaderboard (script 161); before that, how
/// many matches are left and the way to the matches. A read that failed
/// says so, with a retry, instead of "updating your matches..." for ever
/// (audit M-06).
class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.fixtures,
    required this.standing,
    required this.onOpenMatches,
    required this.onOpenLeaders,
    required this.onRetry,
  });

  final AsyncValue<List<CurrentMonthFixtureItemDto>> fixtures;
  final _MonthStanding? standing;
  final VoidCallback onOpenMatches;
  final VoidCallback onOpenLeaders;

  /// Reads the month's matches and the seasons again.
  final VoidCallback onRetry;

  /// The failure to show: only while there is nothing older to show
  /// instead (a failed refresh keeps the last list).
  static AppError? _failure(AsyncValue<Object?> value) {
    if (value.hasValue || !value.hasError) return null;
    final Object? error = value.error;
    return error is AppError
        ? error
        : const AppError.transient(
            'client.unexpected',
            'Something went wrong. Please try again.',
          );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Only kickoffs still ahead can be predicted -- the lock rule of the
    // prediction card and [pendingPredictionsProvider]. The feed also
    // carries the month's played fixtures, which the label must not call
    // available.
    final DateTime nowUtc = DateTime.now().toUtc();
    final int? fixtureCount = fixtures.value
        ?.where(
          (item) =>
              DateTime.tryParse(
                item.fixture.kickoffAt ?? '',
              )?.toUtc().isAfter(nowUtc) ??
              false,
        )
        .length;
    final AppError? failure = _failure(fixtures);
    final _MonthStanding? place = failure == null ? standing : null;
    // Script 162: a card like the others, not a second blue block beside
    // the pending card's button -- one solid blue action per screen. Its
    // figures are white, its secondary lines grey, its action an outline
    // in the text blue (AAA on the card).
    final TextStyle onCard = TextStyle(color: tokens.textPrimary);
    final TextStyle onCardSecondary = TextStyle(color: tokens.textSecondary);
    final ButtonStyle cardButton = OutlinedButton.styleFrom(
      foregroundColor: tokens.primaryText,
      side: BorderSide(color: tokens.primaryText),
      minimumSize: const Size.fromHeight(AppSizes.controlMd),
      // A button's textStyle replaces the theme's instead of merging
      // with it, so the family has to be named or the label falls
      // back to the system font.
      textStyle: const TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: AppFontSize.s16,
        fontWeight: FontWeight.w800,
      ),
    );
    final String countLine = fixtureCount == null
        ? 'جارٍ تحديث مبارياتك...'
        : _monthFixturesLabel(fixtureCount);
    return Container(
      key: const Key('home.overview'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  place == null ? 'لوحة النخبة' : 'ترتيبك هذا الشهر',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(
                place == null
                    ? Icons.auto_awesome_rounded
                    : Icons.leaderboard_rounded,
                color: tokens.primaryText,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (failure != null) ...<Widget>[
            Text(
              ErrorPresenter.message(failure),
              key: const Key('home.overview.error'),
              style: onCardSecondary.copyWith(fontSize: AppFontSize.s13),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              key: const Key('home.overview.retry'),
              onPressed: onRetry,
              style: cardButton,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.retry),
            ),
          ] else if (place != null) ...<Widget>[
            // The place first, the points at the other end: the two
            // figures a player opens the app for.
            Row(
              key: const Key('home.overview.standing'),
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Text(
                  '${place.rank}',
                  key: const Key('home.overview.rank'),
                  style: onCard.copyWith(
                    fontSize: AppFontSize.s26,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      'من ${place.players}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: onCardSecondary.copyWith(
                        fontSize: AppFontSize.s13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  l10n.boardPoints(place.points),
                  key: const Key('home.overview.points'),
                  style: onCard.copyWith(
                    fontSize: AppFontSize.s18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                key: const Key('home.overview.next'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceHigh,
                  borderRadius: AppRadius.brXxl,
                ),
                child: Text(
                  place.leads
                      ? l10n.boardYouLead
                      : place.nextPoints != null && place.nextRank != null
                      ? l10n.boardGapToRank(
                          l10n.boardPoints(place.nextPoints!),
                          place.nextRank!,
                        )
                      : countLine,
                  style: TextStyle(
                    color: tokens.primaryText,
                    fontSize: AppFontSize.s13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              countLine,
              key: const Key('home.overview.count'),
              style: onCardSecondary.copyWith(fontSize: AppFontSize.s12),
            ),
          ] else
            Text(
              countLine,
              style: onCardSecondary.copyWith(fontSize: AppFontSize.s13),
            ),
          const SizedBox(height: AppSpacing.md),
          if (place != null && failure == null)
            OutlinedButton(
              key: const Key('home.overview.leaders'),
              onPressed: onOpenLeaders,
              style: cardButton,
              child: const Text('عرض الترتيب'),
            )
          else
            OutlinedButton(
              key: const Key('home.startPredicting'),
              onPressed: onOpenMatches,
              style: cardButton,
              child: const Text('ابدأ التوقع'),
            ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.action,
    required this.onAction,
  });

  final String title;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        TextButton(
          key: const Key('home.viewAll'),
          onPressed: onAction,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(action),
              const SizedBox(width: AppSpacing.xs),
              const ForwardChevron(size: AppSizes.iconSm),
            ],
          ),
        ),
      ],
    );
  }
}

String _monthFixturesLabel(int count) {
  final int tail = count % 100;
  if (count == 0) return 'لا مباريات متاحة هذا الشهر';
  if (count == 1) return 'مباراة واحدة متاحة هذا الشهر';
  if (count == 2) return 'مباراتان متاحتان هذا الشهر';
  if (tail >= 3 && tail <= 10) return '$count مباريات متاحة هذا الشهر';
  return '$count مباراة متاحة هذا الشهر';
}
