// The month's groups tab (imp05a), moved as it was.
part of 'h2h_admin_tabs.dart';

// ---------------------------------------------------------------------------
// المجموعات

/// Every group of the month: its table, the matches of a round, and a late
/// seat in an empty place.
class H2hAdminGroupsTab extends ConsumerStatefulWidget {
  /// Creates the tab for the month containing [day] (the server's month
  /// when null), under [header].
  const H2hAdminGroupsTab({super.key, required this.day, required this.header});

  /// A day of the month shown, or null for the current one.
  final String? day;

  /// The dashboard's header, drawn first in the list.
  final List<Widget> header;

  @override
  ConsumerState<H2hAdminGroupsTab> createState() => _H2hAdminGroupsTabState();
}

class _H2hAdminGroupsTabState extends ConsumerState<H2hAdminGroupsTab> {
  /// The group whose matches are open, by id.
  String? _open;

  /// The round shown for the open group.
  int? _round;

  void _reload() => ref.invalidate(adminH2hGroupsProvider(widget.day));

  Future<void> _seat(H2hAdminGroupDto group, String monthStart) async {
    final String? message = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => _LateSeatDialog(
        group: group,
        day: widget.day,
        monthStart: monthStart,
      ),
    );
    if (message == null || !mounted) return;
    _snack(context, message);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<H2hAdminGroupsDto> groups = ref.watch(
      adminH2hGroupsProvider(widget.day),
    );
    return ListView(
      key: const Key('admin.h2h.groups.list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: <Widget>[
        ...widget.header,
        ...groups.when<List<Widget>>(
          loading: _loading,
          error: (Object error, _) =>
              _failed(error, _reload, 'تعذّر تحميل المجموعات'),
          data: (H2hAdminGroupsDto data) => _content(context, data),
        ),
      ],
    );
  }

  List<Widget> _content(BuildContext context, H2hAdminGroupsDto data) {
    final int free = <int>[
      for (final H2hAdminGroupDto g in data.groups) g.freeSlots.length,
    ].fold(0, (int a, int b) => a + b);
    final List<H2hAdminGroupDto> elite = h2hEliteGroupsOf(data);
    return <Widget>[
      AdminCard(
        key: const Key('admin.h2h.groups.summary'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(h2hMonthLabel(data.monthStart), style: _heading(context)),
            const SizedBox(height: AppSpacing.xs),
            Text(
              data.drawn
                  ? 'المقاعد: ${data.seatedCount} · المجموعات: '
                        '${data.groups.length} · مقاعد شاغرة: $free'
                  : 'لم تُجرَ قرعة هذا الشهر بعد',
              style: _muted(context),
            ),
            if (elite.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              AdminSecondaryButton(
                key: const Key('admin.h2h.groups.shareElite'),
                label:
                    'صورة ترتيب المجموعات ${h2hEliteCountWords(data.monthStart)}',
                icon: Icons.ios_share_rounded,
                onPressed: () => unawaited(
                  showH2hStandingsShare(
                    context,
                    heading: 'ترتيب دوري المواجهات',
                    subheading:
                        'مجموعات النخبة ${h2hEliteCountWords(data.monthStart)} · '
                        '${h2hMonthLabel(data.monthStart)}',
                    groups: <H2hShareStandings>[
                      for (final H2hAdminGroupDto g in elite)
                        h2hShareStandingsOf(data.monthStart, g),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      if (data.groups.isEmpty)
        const Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'لا مجموعات في هذا الشهر',
            key: Key('admin.h2h.groups.empty'),
            textAlign: TextAlign.center,
          ),
        ),
      for (final H2hAdminGroupDto group in data.groups) ...<Widget>[
        _groupCard(context, data, group),
        const SizedBox(height: AppSpacing.sm),
      ],
    ];
  }

  Widget _groupCard(
    BuildContext context,
    H2hAdminGroupsDto data,
    H2hAdminGroupDto group,
  ) {
    final bool open = _open == group.leagueId;
    final int size = group.standings.length;
    return AdminCard(
      key: Key('admin.h2h.group.${group.leagueId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            h2hGroupTitle(data.monthStart, group.division, group.groupIndex),
            style: _heading(context),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            h2hUsesEliteDraw(data.monthStart)
                ? '$size لاعباً · ${group.freeSlots.length} مقاعد شاغرة · '
                      '${group.promotionZone > 0 ? h2hCupLegend(group.promotionZone) : 'بلا كأس'}'
                : '$size لاعباً · ${group.freeSlots.length} مقاعد شاغرة · '
                      'يصعد ${group.promotionZone} · يهبط ${group.relegationZone}',
            style: _muted(context),
          ),
          const SizedBox(height: AppSpacing.sm),
          H2hStandingsTable(
            standings: group.standings,
            promotionZone: group.promotionZone,
            relegationZone: group.relegationZone,
            eliteDraw: h2hUsesEliteDraw(data.monthStart),
            keyPrefix: 'admin.h2h.group.${group.leagueId}.table',
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              AdminSecondaryButton(
                key: Key('admin.h2h.group.${group.leagueId}.matches'),
                label: open ? 'إخفاء المواجهات' : 'مواجهات الجولات',
                semanticsLabel:
                    '${open ? 'إخفاء المواجهات' : 'مواجهات الجولات'}: '
                    '${h2hGroupTitle(data.monthStart, group.division, group.groupIndex)}',
                icon: Icons.sports_kabaddi_rounded,
                onPressed: data.rounds.isEmpty
                    ? null
                    : () => setState(() {
                        _open = open ? null : group.leagueId;
                        _round = data.rounds.last.round;
                      }),
              ),
              AdminSecondaryButton(
                key: Key('admin.h2h.group.${group.leagueId}.shareStandings'),
                label: 'صورة الترتيب',
                semanticsLabel:
                    'صورة الترتيب: '
                    '${h2hGroupTitle(data.monthStart, group.division, group.groupIndex)}',
                icon: Icons.ios_share_rounded,
                onPressed: group.standings.isEmpty
                    ? null
                    : () => unawaited(
                        showH2hStandingsShare(
                          context,
                          heading: 'ترتيب دوري المواجهات',
                          subheading:
                              '${h2hGroupTitle(data.monthStart, group.division, group.groupIndex)} · ${h2hMonthLabel(data.monthStart)}',
                          groups: <H2hShareStandings>[
                            h2hShareStandingsOf(data.monthStart, group),
                          ],
                        ),
                      ),
              ),
              if (group.freeSlots.isNotEmpty)
                AdminSecondaryButton(
                  key: Key('admin.h2h.group.${group.leagueId}.seat'),
                  label: 'إضافة لاعب متأخر',
                  icon: Icons.person_add_alt_1_rounded,
                  onPressed: () => unawaited(_seat(group, data.monthStart)),
                ),
            ],
          ),
          if (open) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final H2hRoundDto r in data.rounds)
                  ChoiceChip(
                    key: Key(
                      'admin.h2h.group.${group.leagueId}.round.${r.round}',
                    ),
                    label: Text('ج${r.round}'),
                    selected: _round == r.round,
                    onSelected: (_) => setState(() => _round = r.round),
                  ),
              ],
            ),
            if (_round != null)
              _GroupRound(
                leagueId: group.leagueId,
                round: _round!,
                day: widget.day,
                groupTitle: h2hGroupTitle(
                  data.monthStart,
                  group.division,
                  group.groupIndex,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Every match of one round of one group: names and stored points.
class _GroupRound extends ConsumerWidget {
  const _GroupRound({
    required this.leagueId,
    required this.round,
    required this.day,
    required this.groupTitle,
  });

  final String leagueId;
  final int round;
  final String? day;

  /// The group's name, for the picture of its matches.
  final String groupTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<H2hGroupRoundDto> value = ref.watch(
      adminH2hGroupRoundProvider((leagueId: leagueId, round: round, day: day)),
    );
    final List<Widget> children = value.when<List<Widget>>(
      loading: _loading,
      error: (Object error, _) => _failed(
        error,
        () => ref.invalidate(
          adminH2hGroupRoundProvider((
            leagueId: leagueId,
            round: round,
            day: day,
          )),
        ),
        'تعذّر تحميل المواجهات',
      ),
      data: (H2hGroupRoundDto data) => <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            'الجولة ${data.round} · ${h2hDayLabel(data.day)} · '
            '${h2hRoundStatusLabel(data.status)}',
            style: _heading(context),
          ),
        ),
        if (data.matchesHidden)
          Padding(
            key: Key('admin.h2h.group.$leagueId.secret.$round'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              '$h2hSecretPairs ${h2hRevealLabel(data.revealsAt)}',
              style: _muted(context),
            ),
          ),
        if (data.secretToPlayers)
          Padding(
            key: Key('admin.h2h.group.$leagueId.ownerOnly.$round'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              '$h2hOwnerOnlyPairs ${h2hRevealLabel(data.revealsAt)}',
              style: _muted(context),
            ),
          ),
        if (!data.matchesHidden && data.matches.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AdminSecondaryButton(
              key: Key('admin.h2h.group.$leagueId.shareMatches.$round'),
              label: 'صورة مواجهات الجولة',
              icon: Icons.ios_share_rounded,
              onPressed: () => unawaited(
                showH2hMatchesShare(
                  context,
                  heading: 'مواجهات الجولة ${data.round}',
                  subheading: '${h2hDayLabel(data.day)} · $groupTitle',
                  groups: <H2hShareMatches>[
                    H2hShareMatches(
                      title: groupTitle,
                      status: data.status,
                      matches: data.matches,
                      day: data.day,
                    ),
                  ],
                ),
              ),
            ),
          ),
        for (final H2hGroupMatchDto m in data.matches)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              '${m.homeName.isEmpty ? h2hUnnamed : m.homeName} '
              '${m.homePoints ?? '-'} × '
              '${m.awayPoints == null ? '-' : h2hPointsLabel(m.awayPoints!)} '
              '${m.awayUserId == null ? h2hEmptySeatName(data.day) : ((m.awayName ?? '').isEmpty ? h2hUnnamed : m.awayName!)}'
              // NK216_18
              '${m.awayAbsent ? ' · غاب الخصم' : ''}'
              '${_winnerNote(m.winner)}',
              // NK172_058
              style: context.text.bodyMedium?.copyWith(
                color: context.tokens.textPrimary,
              ),
            ),
          ),
      ],
    );
    return Column(
      key: Key('admin.h2h.group.$leagueId.view.$round'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  static String _winnerNote(String? winner) => switch (winner) {
    'home' => ' · يتقدم الأول',
    'away' => ' · يتقدم الثاني',
    'draw' => ' · تعادل',
    'home_point' => ' · نقطة للأول',
    'away_point' => ' · نقطة للثاني',
    'none' => ' · خسر الطرفان',
    _ => '',
  };
}

/// Finds a player by name or email and seats them in an empty place of
/// [group]. Pops with the message to show, or null when cancelled.
class _LateSeatDialog extends ConsumerStatefulWidget {
  const _LateSeatDialog({
    required this.group,
    required this.day,
    required this.monthStart,
  });

  final H2hAdminGroupDto group;
  final String? day;

  /// The month of the group, to name it as the players do.
  final String monthStart;

  @override
  ConsumerState<_LateSeatDialog> createState() => _LateSeatDialogState();
}

class _LateSeatDialogState extends ConsumerState<_LateSeatDialog> {
  final TextEditingController _search = TextEditingController();
  List<UserSummaryDto> _found = const <UserSummaryDto>[];
  UserSummaryDto? _picked;
  late int _slot = widget.group.freeSlots.first;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final String query = _search.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final Result<UserListDto> result = await ref
        .read(adminApiProvider)
        .listUsers(search: query, limit: 20);
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (result) {
        case Ok<UserListDto>(:final value):
          _found = value.users;
          _picked = null;
          if (value.users.isEmpty) _error = 'لا لاعب بهذا الاسم أو البريد';
        case Err<UserListDto>(:final error):
          _error = h2hAdminErrorMessage(error);
      }
    });
  }

  Future<void> _add() async {
    final UserSummaryDto? picked = _picked;
    if (picked == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final Result<bool> result = await ref
        .read(adminApiProvider)
        .addH2hSeat(
          H2hSeatRequestDto(
            leagueId: widget.group.leagueId,
            userId: picked.id,
            slot: _slot,
            day: widget.day,
          ),
        );
    if (!mounted) return;
    switch (result) {
      case Ok<bool>():
        Navigator.of(context).pop(
          'أُضيف ${picked.displayName.isEmpty ? h2hUnnamed : picked.displayName}'
          ' في المقعد ${_slot + 1}',
        );
      case Err<bool>(:final error):
        setState(() {
          _busy = false;
          _error = h2hAdminErrorMessage(error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'لاعب متأخر في ${h2hGroupTitle(widget.monthStart, widget.group.division, widget.group.groupIndex)}',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(h2hLateSeatNote(widget.monthStart), style: _muted(context)),
              const SizedBox(height: AppSpacing.sm),
              AdminTextField(
                key: const Key('admin.h2h.seat.search'),
                controller: _search,
                hint: 'الاسم أو البريد كاملاً',
                prefixIcon: Icons.search_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              AdminSecondaryButton(
                key: const Key('admin.h2h.seat.find'),
                label: 'بحث',
                icon: Icons.search_rounded,
                loading: _busy && _picked == null,
                onPressed: _busy ? null : () => unawaited(_find()),
              ),
              for (final UserSummaryDto u in _found)
                ListTile(
                  key: Key('admin.h2h.seat.user.${u.id}'),
                  selected: _picked?.id == u.id,
                  leading: Icon(
                    _picked?.id == u.id
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                  ),
                  title: Text(
                    u.displayName.isEmpty ? h2hUnnamed : u.displayName,
                  ),
                  subtitle: u.email == null ? null : Text(u.email!),
                  contentPadding: EdgeInsets.zero,
                  onTap: () => setState(() => _picked = u),
                ),
              if (_picked != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                DropdownButton<int>(
                  key: const Key('admin.h2h.seat.slot'),
                  value: _slot,
                  isExpanded: true,
                  items: <DropdownMenuItem<int>>[
                    for (final int slot in widget.group.freeSlots)
                      DropdownMenuItem<int>(
                        value: slot,
                        child: Text('المقعد ${slot + 1}'),
                      ),
                  ],
                  onChanged: (int? slot) {
                    if (slot != null) setState(() => _slot = slot);
                  },
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _error!,
                  key: const Key('admin.h2h.seat.error'),
                  style: context.text.bodySmall?.copyWith(
                    color: context.tokens.errorText,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('admin.h2h.seat.cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('admin.h2h.seat.add'),
          onPressed: _busy || _picked == null ? null : () => unawaited(_add()),
          child: const Text('إضافة'),
        ),
      ],
    );
  }
}
