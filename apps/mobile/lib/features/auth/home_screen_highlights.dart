// The highlight rows and their states (imp05d), moved as they were.
part of 'home_screen.dart';

/// The matches the home page highlights: today's, earliest kickoff first;
/// on a day without matches, the nearest upcoming day's instead, so the
/// section never promises "today" and shows another day.
class _Highlights {
  const _Highlights(this.items, {required this.isToday});

  factory _Highlights.from(List<CurrentMonthFixtureItemDto> all) {
    final DateTime now = DateTime.now();
    final DateTime today = RiyadhDayTurnover.dayKeyOf(now);
    final List<(DateTime, CurrentMonthFixtureItemDto)> dated =
        <(DateTime, CurrentMonthFixtureItemDto)>[
          for (final CurrentMonthFixtureItemDto item in all)
            if (DateTime.tryParse(item.fixture.kickoffAt ?? '')
                case final DateTime kickoff)
              (kickoff.toLocal(), item),
        ]..sort((a, b) => a.$1.compareTo(b.$1));

    // A kickoff belongs to its Riyadh day, the day the matches tab and the
    // server file it under.
    bool sameDay(DateTime kickoff, DateTime day) {
      final DateTime a = RiyadhDayTurnover.dayKeyOf(kickoff);
      return a.year == day.year && a.month == day.month && a.day == day.day;
    }

    final List<CurrentMonthFixtureItemDto> todays =
        <CurrentMonthFixtureItemDto>[
          for (final (DateTime kickoff, CurrentMonthFixtureItemDto item)
              in dated)
            if (sameDay(kickoff, today)) item,
        ];
    if (todays.isNotEmpty) {
      // script 126: the matches in play first, then those still to come,
      // then those over; kickoff order within each.
      int rank(CurrentMonthFixtureItemDto item) {
        final DateTime? kickoff = DateTime.tryParse(
          item.fixture.kickoffAt ?? '',
        );
        if (kickoff != null && kickoff.isAfter(now)) return 1;
        return _isOver(item) ? 2 : 0;
      }

      final List<CurrentMonthFixtureItemDto> ranked =
          <CurrentMonthFixtureItemDto>[
            for (int r = 0; r < 3; r++)
              for (final CurrentMonthFixtureItemDto item in todays)
                if (rank(item) == r) item,
          ];
      return _Highlights(
        ranked.take(HomeScreen.highlightCount).toList(growable: false),
        isToday: true,
      );
    }

    DateTime? nextDay;
    for (final (DateTime kickoff, CurrentMonthFixtureItemDto _) in dated) {
      if (kickoff.isAfter(now)) {
        nextDay = RiyadhDayTurnover.dayKeyOf(kickoff);
        break;
      }
    }
    final DateTime? day = nextDay;
    if (day == null) {
      return const _Highlights(<CurrentMonthFixtureItemDto>[], isToday: false);
    }
    return _Highlights(
      <CurrentMonthFixtureItemDto>[
        for (final (DateTime kickoff, CurrentMonthFixtureItemDto item) in dated)
          if (sameDay(kickoff, day)) item,
      ].take(HomeScreen.highlightCount).toList(growable: false),
      isToday: false,
    );
  }

  final List<CurrentMonthFixtureItemDto> items;
  final bool isToday;
}

/// Whether [item] is over (script 126): its result recorded, the live feed
/// says finished, or past the live window since kickoff.
bool _isOver(CurrentMonthFixtureItemDto item) {
  if (item.resultHomeGoals != null && item.resultAwayGoals != null) {
    return true;
  }
  if (item.liveFinished ?? false) return true;
  final DateTime? kickoff = DateTime.tryParse(item.fixture.kickoffAt ?? '');
  return kickoff != null &&
      !kickoff.isAfter(DateTime.now()) &&
      !isFixtureLive(item.fixture.kickoffAt);
}

/// One highlighted match: league and kickoff on top, then home crest and
/// name, "vs" in the reader's language, away name and crest.
class _HighlightRow extends ConsumerWidget {
  const _HighlightRow({required this.item, required this.onTap});

  final CurrentMonthFixtureItemDto item;
  final VoidCallback onTap;

  /// Crests at the size the matches tab gives them room for: team
  /// identity before density (2026-10-26).
  static const double _crestSize = 34;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final catalogById = ref.watch(teamCatalogByIdProvider);
    final SeasonFixtureCardDto fixture = item.fixture;
    final ResolvedTeamIdentity home = resolveTeamIdentity(
      catalog: null,
      catalogById: catalogById,
      teamId: fixture.homeTeamId,
      teamName: fixture.homeTeam,
    );
    final ResolvedTeamIdentity away = resolveTeamIdentity(
      catalog: null,
      catalogById: catalogById,
      teamId: fixture.awayTeamId,
      teamName: fixture.awayTeam,
    );
    final DateTime? kickoff = DateTime.tryParse(
      fixture.kickoffAt ?? '',
    )?.toLocal();
    final String league = fixture.leagueName ?? item.competitionName;
    // script 126: where the match stands, and its score once it has one.
    final bool over = _isOver(item);
    final bool started = kickoff != null && !kickoff.isAfter(DateTime.now());
    final bool hasResult =
        item.resultHomeGoals != null && item.resultAwayGoals != null;
    final int? shownHome = hasResult
        ? item.resultHomeGoals
        : item.liveHomeGoals;
    final int? shownAway = hasResult
        ? item.resultAwayGoals
        : item.liveAwayGoals;
    final bool live = started && !over;
    final bool scored = shownHome != null && shownAway != null;
    // The state sits in the middle, where the eye already goes (script
    // 161): the score once there is one, else the kickoff, else "live";
    // the line above says "live" or "over" only beside a score.
    final String meta = over
        ? '$league · انتهت'
        : live && scored
        ? '$league · مباشر'
        : league;

    Widget crest(ResolvedTeamIdentity team) => TeamLogo(
      displayName: team.displayName,
      crestSlug: team.crestSlug,
      crestTeamId: team.crestTeamId,
      assetPath: team.assetPath,
      brandColor: team.brandColor,
      size: _crestSize,
    );
    // Two lines before an ellipsis: the state pill took room from the
    // names, and a long club name must still read whole (script 161).
    Widget teamName(ResolvedTeamIdentity team, TextAlign align) => Text(
      team.displayName,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      style: TextStyle(
        color: tokens.textPrimary,
        fontSize: AppFontSize.s13,
        fontWeight: FontWeight.w700,
      ),
    );

    return Material(
      key: Key('home.highlight.${fixture.fixtureId}'),
      color: tokens.surface,
      borderRadius: AppRadius.brLg,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.brLg,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: AppRadius.brLg,
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            children: <Widget>[
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: AppFontSize.s12,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        crest(home),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(child: teamName(home, TextAlign.start)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    // Arabic in an Arabic row, not a Latin "Vs" (UI-29);
                    // the score instead once there is one (script 126).
                    child: _HighlightState(
                      fixtureId: fixture.fixtureId,
                      score: shownHome != null && shownAway != null
                          ? orientedScoreLabel(context, shownHome, shownAway)
                          : null,
                      live: live,
                      kickoff: !started && kickoff != null
                          ? formatKickoffTime(context, fixture.kickoffAt!)
                          : null,
                    ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        Flexible(child: teamName(away, TextAlign.end)),
                        const SizedBox(width: AppSpacing.sm),
                        crest(away),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The middle of a highlighted match: its score (red-edged while live),
/// else its kickoff time, else "live", else "vs".
class _HighlightState extends StatelessWidget {
  const _HighlightState({
    required this.fixtureId,
    required this.score,
    required this.live,
    required this.kickoff,
  });

  final String fixtureId;
  final String? score;
  final bool live;
  final String? kickoff;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final String? shownScore = score;
    final String? shownKickoff = kickoff;
    final Widget label;
    if (shownScore != null) {
      label = Text(
        shownScore,
        key: Key('home.highlight.score.$fixtureId'),
        textDirection: TextDirection.ltr,
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: AppFontSize.s16,
          fontWeight: FontWeight.w800,
        ),
      );
    } else if (live) {
      label = Row(
        key: Key('home.highlight.live.$fixtureId'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: tokens.error,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            'مباشر',
            style: TextStyle(
              color: tokens.errorText,
              fontSize: AppFontSize.s12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      );
    } else if (shownKickoff != null) {
      label = Text(
        shownKickoff,
        key: Key('home.highlight.kickoff.$fixtureId'),
        maxLines: 1,
        style: TextStyle(
          color: tokens.textPrimary,
          fontSize: AppFontSize.s13,
          fontWeight: FontWeight.w800,
        ),
      );
    } else {
      return Text(
        AppLocalizations.of(context).versusShort,
        style: TextStyle(color: tokens.textMuted, fontWeight: FontWeight.w800),
      );
    }
    // At most 88 wide: at large system text the label scales down inside
    // it, so the two clubs keep their crests and names (UI-17).
    return Container(
      constraints: const BoxConstraints(minWidth: 56, maxWidth: 88),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: AppRadius.brSm,
        // Script 162: red is the live dot and its word, never an edge.
        border: Border.all(color: tokens.border),
      ),
      // Sized to the label, centred in the 56 minimum.
      child: Align(
        widthFactor: 1,
        heightFactor: 1,
        child: FittedBox(fit: BoxFit.scaleDown, child: label),
      ),
    );
  }
}
