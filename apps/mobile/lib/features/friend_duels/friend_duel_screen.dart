/// One friend duel room as the server sends it: name, status, seats, the
/// final, the room's table, the reader's rounds and the members. Read only:
/// a round's page is fdl27c, the room's buttons are fdl27d.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_motion.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../h2h/widgets/h2h_parts.dart' show H2hSectionTitle, h2hNameOf;
import '../h2h/widgets/h2h_rounds.dart' show H2hRoundTile;
import '../h2h/widgets/h2h_standings_table.dart';
import 'friend_duel_actions.dart';
import 'friend_duel_providers.dart';
import 'friend_duel_round_screen.dart';
import 'friend_duel_team_round_screen.dart';
import 'friend_duel_teams.dart';
import 'friend_duel_texts.dart';

// NKfdl27b
/// The page of the room [duelId] of the league [groupId].
class FriendDuelScreen extends ConsumerWidget {
  /// Creates the page.
  const FriendDuelScreen({
    required this.groupId,
    required this.duelId,
    super.key,
  });

  /// The league of the room.
  final String groupId;

  /// The room.
  final String duelId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FriendDuelKey key = (groupId: groupId, duelId: duelId);
    final AsyncValue<FriendDuelSheetDto> sheet = ref.watch(
      friendDuelProvider(key),
    );
    // NKtlg11b3
    final FriendDuelSheetDto? room = sheet.value;
    final FriendDuelTiesDto? ties =
        room != null &&
            room.duel.mode == FriendDuelDto.modeTeams &&
            room.rounds.isNotEmpty
        ? ref.watch(friendDuelTiesProvider(key)).value
        : null;
    final FriendDuelRoundNames? names = ties == null
        ? null
        : friendDuelRoundNames(ties);
    return Scaffold(
      appBar: AppBar(title: Text(sheet.value?.duel.name ?? friendDuelsTitle)),
      body: sheet.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  friendDuelErrorMessage(ErrorPresenter.asAppError(error)),
                  key: const Key('duel.error'),
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  key: const Key('duel.retry'),
                  onPressed: () => ref.invalidate(friendDuelProvider(key)),
                  child: const Text('أعد المحاولة'),
                ),
              ],
            ),
          ),
        ),
        data: (data) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(friendDuelProvider(key));
            ref.invalidate(friendDuelTiesProvider(key));
            try {
              await ref.read(friendDuelProvider(key).future);
            } on Object {
              // The page draws the failure itself.
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            // NKdfx01b: the last button scrolls clear of the system bar.
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md + MediaQuery.paddingOf(context).bottom,
            ),
            children: _sections(context, data, names),
          ),
        ),
      ),
    );
  }

  List<Widget> _sections(
    BuildContext context,
    FriendDuelSheetDto data,
    FriendDuelRoundNames? names,
  ) {
    final AppTokens t = context.tokens;
    final FriendDuelDto duel = data.duel;
    final bool isTeams = duel.mode == FriendDuelDto.modeTeams;
    // NKtlg11b3
    // An individual room's final is numbered by its seats. A team room's
    // rounds are the legs of its ties, so [names] says which are the final's
    // and what each is called; without the ties none is claimed to be.
    final int finalRound = duel.size;
    bool isFinalRound(int round) => isTeams
        ? names?.finalRounds.contains(round) ?? false
        : round == finalRound;
    String? titleOf(int round) => isTeams
        ? names?.titles[round]
        : round == finalRound
        ? 'النهائي'
        : null;
    final FriendDuelFinalDto? last = data.finalMatch;
    final String? winner = last?.winnerUserId == last?.firstUserId
        ? last?.firstName
        : last?.secondName;
    final TextStyle? soft = context.text.bodyMedium?.copyWith(
      color: t.textSecondary,
    );
    const Widget gap = SizedBox(height: AppSpacing.sm);
    const Widget wide = SizedBox(height: AppSpacing.lg);
    return <Widget>[
      Text(
        friendDuelStatusLabel(duel.status, suspended: duel.suspended),
        key: const Key('duel.status'),
        style: context.text.titleMedium?.copyWith(
          color: t.textPrimary,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(
        'المقاعد: ${friendDuelSeatsLabel(duel.memberCount, duel.size)}',
        key: const Key('duel.seats'),
        style: soft,
      ),
      FriendDuelActions(duel: duel),
      if (last != null) ...<Widget>[
        wide,
        const H2hSectionTitle(text: 'مباراة النهائي'),
        gap,
        Text(
          '${h2hNameOf(last.firstName)} ضد ${h2hNameOf(last.secondName)}',
          key: const Key('duel.final'),
        ),
        if (last.winnerUserId != null)
          Text(
            '${friendDuelChampionLabel(duel.name)}: '
            '${h2hNameOf(duel.championTeamName ?? winner)}',
            key: const Key('duel.champion'),
            style: context.text.titleSmall?.copyWith(color: t.textPrimary),
          ),
        if (friendDuelOutcomeLabel(last.outcome).isNotEmpty)
          Text(friendDuelOutcomeLabel(last.outcome), style: soft),
      ],
      if (data.standings.isNotEmpty) ...<Widget>[
        wide,
        const H2hSectionTitle(text: 'ترتيب الغرفة'),
        gap,
        H2hStandingsTable(
          standings: data.standings,
          promotionZone: 0,
          relegationZone: 0,
          eliteDraw: false,
          keyPrefix: 'duel.standings',
        ),
      ],
      if (data.rounds.isNotEmpty) ...<Widget>[
        wide,
        const H2hSectionTitle(text: 'جولاتك'),
        gap,
        // The server sends the oldest first; the round being played is read
        // first, then the coming ones, then the finished, newest first.
        for (final H2hRoundViewDto r in _readingOrder(data.rounds)) ...<Widget>[
          _OpenRound(
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => isTeams
                    ? FriendDuelTeamRoundScreen(
                        groupId: groupId,
                        duelId: duelId,
                        round: r.round,
                        isFinal: isFinalRound(r.round),
                        title: titleOf(r.round),
                      )
                    : FriendDuelRoundScreen(
                        groupId: groupId,
                        duelId: duelId,
                        round: r.round,
                        isFinal: r.round == finalRound,
                        opponentName: r.opponentName,
                      ),
              ),
            ),
            child: H2hRoundTile(round: r, title: titleOf(r.round)),
          ),
          gap,
        ],
        // The rules come after the rounds: the round being played is what a
        // member opens the room for, not seven lines of how it is decided.
        // NKscr05a: the rules come after the rounds, folded.
        if (isTeams) ...<Widget>[
          wide,
          _HowToRow(howTo: friendDuelTeamsHowTo, soft: soft),
        ],
      ],
      wide,
      if (isTeams) FriendDuelTeams(sheet: data),
      if (!isTeams) const H2hSectionTitle(text: 'الأعضاء'),
      if (!isTeams) gap,
      for (final FriendDuelMemberDto m in data.members)
        if (!isTeams)
          Padding(
            key: Key('duel.member.${m.userId}'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              m.isCreator
                  ? '${h2hNameOf(m.displayName)} (صاحب الغرفة)'
                  : h2hNameOf(m.displayName),
              style: context.text.bodyMedium?.copyWith(color: t.textPrimary),
            ),
          ),
    ];
  }
}

/// The rounds in reading order: the live or open one first, then the coming
/// ones (oldest first), then the finished and voided (newest first).
List<H2hRoundViewDto> _readingOrder(List<H2hRoundViewDto> rounds) {
  bool current(H2hRoundViewDto r) => r.status == 'live' || r.status == 'open';
  bool coming(H2hRoundViewDto r) => r.status == 'upcoming';
  return <H2hRoundViewDto>[
    ...rounds.where(current),
    ...rounds.where(coming),
    ...rounds.where((r) => !current(r) && !coming(r)).toList().reversed,
  ];
}

// NKfdl27c
/// A round's tile that opens the round's page.
class _OpenRound extends StatelessWidget {
  const _OpenRound({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      hint: 'تفاصيل الجولة',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    ),
  );
}

/// The room's rule, folded (NKscr05a): one closed row that opens into the
/// full text and closes again. The title stays readable when closed.
class _HowToRow extends StatefulWidget {
  const _HowToRow({required this.howTo, required this.soft});

  final String howTo;
  final TextStyle? soft;

  @override
  State<_HowToRow> createState() => _HowToRowState();
}

class _HowToRowState extends State<_HowToRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          container: true,
          button: true,
          expanded: _open,
          onTap: () => setState(() => _open = !_open),
          child: ExcludeSemantics(
            child: InkWell(
              key: const Key('duel.howTo'),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: <Widget>[
                    Expanded(child: H2hSectionTitle(text: 'كيف تُحسم الجولة؟')),
                    Icon(
                      _open
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: context.tokens.textSecondary,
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
          alignment: AlignmentDirectional.topStart,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(widget.howTo, style: widget.soft),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
