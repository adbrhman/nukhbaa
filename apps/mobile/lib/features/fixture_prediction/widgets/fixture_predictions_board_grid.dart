// The board grid, its pinned headers and the day cards (imp05c),
// moved as they were.
part of 'fixture_predictions_board_page.dart';

/// The table: player names stay put on the reading side while the match
/// columns scroll sideways; the whole table scrolls down under its match
/// headers, which stay pinned on top and follow the columns sideways
/// (batch 157).
class _Board extends StatefulWidget {
  const _Board({
    required this.columns,
    required this.players,
    required this.heroes,
    required this.invites,
  });

  final List<_Column> columns;
  final List<_Player> players;

  /// Whether other players' unreacted cells carry the faint reaction icon.
  final bool invites;

  /// Each match's hero of the day, by fixture id: every one for an admin,
  /// the viewer's own for a player.
  final Map<String, DayHero> heroes;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  /// The pinned headers' sideways scroll and the cells' own: each follows
  /// the other, so a header always sits over its column.
  final ScrollController _headers = ScrollController();
  final ScrollController _cells = ScrollController();
  bool _following = false;

  @override
  void initState() {
    super.initState();
    _headers.addListener(() => _follow(_headers, _cells));
    _cells.addListener(() => _follow(_cells, _headers));
  }

  void _follow(ScrollController from, ScrollController to) {
    if (_following || !from.hasClients || !to.hasClients) return;
    final ScrollPosition target = to.position;
    final double offset = from.offset.clamp(
      target.minScrollExtent,
      target.maxScrollExtent,
    );
    if (offset == target.pixels) return;
    _following = true;
    to.jumpTo(offset);
    _following = false;
  }

  @override
  void dispose() {
    _headers.dispose();
    _cells.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final List<_Column> columns = widget.columns;
    final List<_Player> players = widget.players;
    final Map<String, DayHero> heroes = widget.heroes;
    // Two team lines, the result and the column's mark: taller with large
    // text.
    final double scaled = MediaQuery.textScalerOf(context).scale(52) + 12;
    final double headerHeight = scaled > _headerHeight ? scaled : _headerHeight;
    return SliverMainAxisGroup(
      key: const Key('fixturePredictions.board'),
      slivers: <Widget>[
        SliverPersistentHeader(
          pinned: true,
          delegate: _PinnedHeaders(
            height: headerHeight,
            child: ColoredBox(
              key: const Key('fixturePredictions.pinnedHeaders'),
              color: tokens.background,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SizedBox(
                    width: _nameWidth,
                    child: _HeaderBox(
                      height: headerHeight,
                      child: Text(
                        l10n.fixturePredictionsPlayerHeader,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontWeight: FontWeight.w700,
                          fontSize: AppFontSize.s13,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      key: const Key('fixturePredictions.headers'),
                      controller: _headers,
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: <Widget>[
                          for (final _Column column in columns)
                            _MatchHeader(column: column, height: headerHeight),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          sliver: SliverToBoxAdapter(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: _nameWidth,
                  child: Column(
                    children: <Widget>[
                      for (final _Player player in players)
                        _NameCell(player: player),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: const Key('fixturePredictions.columns'),
                    controller: _cells,
                    scrollDirection: Axis.horizontal,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final _Player player in players)
                          Row(
                            children: <Widget>[
                              for (final _Column column in columns)
                                _PredictionCell(
                                  column: column,
                                  player: player,
                                  invites: widget.invites,
                                  hero:
                                      heroes[column.fixture.fixtureId]
                                              ?.participantId ==
                                          player.participantId
                                      ? heroes[column.fixture.fixtureId]
                                      : null,
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The header row, pinned on top of the table at the header's height.
class _PinnedHeaders extends SliverPersistentHeaderDelegate {
  const _PinnedHeaders({required this.child, required this.height});

  final Widget child;
  final double height;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SizedBox.expand(child: child);

  @override
  bool shouldRebuild(_PinnedHeaders oldDelegate) =>
      oldDelegate.child != child || oldDelegate.height != height;
}

/// The day's cards above the table. Up to [_cardsShownOpen] show as they
/// are; more fold into one line, [summary], that opens and closes them.
class _DayCards extends StatefulWidget {
  const _DayCards({required this.cards, required this.summary});

  final List<Widget> cards;

  /// What the folded line says the cards are.
  final String summary;

  @override
  State<_DayCards> createState() => _DayCardsState();
}

class _DayCardsState extends State<_DayCards> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    if (widget.cards.length <= _cardsShownOpen) {
      return Column(children: widget.cards);
    }
    final AppTokens tokens = context.tokens;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Material(
            color: tokens.surfaceElevated,
            borderRadius: AppRadius.brButton,
            child: InkWell(
              key: const Key('fixturePredictions.cards.toggle'),
              borderRadius: AppRadius.brButton,
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.style_rounded,
                      size: AppSizes.iconSm,
                      color: tokens.goldAccent,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'بطاقات اليوم (${widget.cards.length}): '
                        '${widget.summary}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: AppFontSize.s12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      _open
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: AppSizes.iconSm,
                      color: tokens.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.standard,
          curve: AppMotion.emphasizedOut,
          alignment: Alignment.topCenter,
          child: _open
              ? Column(children: widget.cards)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
