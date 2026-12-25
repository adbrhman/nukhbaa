/// The organizer of a gathering team room deals its players: drag (or tap two)
/// to move and swap, have them distributed, and start. The server computes the
/// balance and decides every change (two-leg-duels-plan.md, tlg10g).
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../h2h/widgets/h2h_parts.dart' show h2hNameOf;
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

// NKtlg10g
/// The distribution page of the room [duelId] of the league [groupId].
class FriendDuelDistributionScreen extends ConsumerStatefulWidget {
  /// Creates the page.
  const FriendDuelDistributionScreen({
    required this.groupId,
    required this.duelId,
    super.key,
  });

  /// The league of the room.
  final String groupId;

  /// The room.
  final String duelId;

  @override
  ConsumerState<FriendDuelDistributionScreen> createState() => _State();
}

class _State extends ConsumerState<FriendDuelDistributionScreen> {
  String? _picked;
  bool _busy = false;

  FriendDuelKey get _key => (groupId: widget.groupId, duelId: widget.duelId);

  /// Sends [call], says what came of it and reads the room again.
  Future<void> _send(
    Future<Result<bool>> Function(FriendDuelsApi api) call, {
    String? done,
    bool leave = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _picked = null;
    });
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final Result<bool> result = await call(ref.read(friendDuelsApiProvider));
    if (!mounted) return;
    setState(() => _busy = false);
    bool ok = false;
    String? note;
    switch (result) {
      case Ok<bool>(:final value):
        ok = value;
        note = value ? done : friendDuelNotDone;
      case Err<bool>(:final error):
        note = friendDuelErrorMessage(error);
    }
    if (note != null) {
      messenger.showSnackBar(SnackBar(content: Text(note)));
    }
    ref.invalidate(friendDuelProvider(_key));
    ref.invalidate(friendDuelBalanceProvider(_key));
    ref.invalidate(friendDuelsProvider(widget.groupId));
    if (leave && ok) navigator.pop();
  }

  Future<void> _move(String userId, String teamId, {String? swapWith}) => _send(
    (api) => api.moveTeamMember(
      widget.groupId,
      widget.duelId,
      teamId,
      userId,
      swapWith: swapWith,
    ),
  );

  Future<void> _start({required bool unbalanced}) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(friendDuelStartButton),
        content: Text(
          unbalanced ? friendDuelStartUnbalanced : friendDuelStartNote,
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('duel.confirm.back'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            key: const Key('duel.confirm.ok'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('ابدأ'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await _send(
      (api) => api.start(widget.groupId, widget.duelId, confirmed: unbalanced),
      done: friendDuelStarted,
      leave: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<FriendDuelSheetDto> sheet = ref.watch(
      friendDuelProvider(_key),
    );
    return Scaffold(
      appBar: AppBar(title: const Text(friendDuelDistributionTitle)),
      body: sheet.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              friendDuelErrorMessage(ErrorPresenter.asAppError(error)),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (data) => ListView(
          // NKdfx01c: the last button scrolls clear of the system bar.
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md + MediaQuery.paddingOf(context).bottom,
          ),
          children: _sections(context, data),
        ),
      ),
    );
  }

  List<Widget> _sections(BuildContext context, FriendDuelSheetDto data) {
    final AppTokens t = context.tokens;
    final FriendDuelDto duel = data.duel;
    if (duel.status != 'gathering' || duel.suspended) {
      return const <Widget>[Text(friendDuelTeamsLocked)];
    }
    final int size = duel.teamSize ?? 0;
    final int wanted = size > 0 ? duel.size ~/ size : 0;
    final Map<String, String?> teamOf = <String, String?>{
      for (final FriendDuelMemberDto m in data.members) m.userId: m.teamId,
    };
    final bool full =
        data.teams.length == wanted &&
        data.teams.every(
          (team) => teamOf.values.where((id) => id == team.id).length == size,
        );
    final FriendDuelBalanceDto? balance = ref
        .watch(friendDuelBalanceProvider(_key))
        .value;
    final bool unbalanced = balance?.unbalanced ?? false;
    final Color tone = unbalanced ? t.errorText : t.successText;
    return <Widget>[
      const Text(friendDuelDragHint),
      if (balance != null) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        Text(
          '$friendDuelBalanceTitle: \u200E${balance.percent}%',
          key: const Key('duel.balance'),
          style: context.text.titleSmall?.copyWith(color: t.textPrimary),
        ),
        const SizedBox(height: AppSpacing.xs),
        LinearProgressIndicator(value: balance.percent / 100, color: tone),
        if (unbalanced)
          Text(
            friendDuelBalanceWarning,
            key: const Key('duel.balance.warning'),
            style: context.text.bodyMedium?.copyWith(color: tone),
          ),
      ],
      const SizedBox(height: AppSpacing.md),
      OutlinedButton(
        key: const Key('duel.dist.auto'),
        // NKfrd01: the server refuses fewer than two teams.
        onPressed: _busy || data.teams.length < 2
            ? null
            : () =>
                  _send((api) => api.distribute(widget.groupId, widget.duelId)),
        child: const Text(friendDuelAutoButton),
      ),
      if (data.teams.length < 2)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(
            friendDuelAutoNeedsTeams,
            key: const Key('duel.dist.auto.note'),
            style: context.text.bodyMedium?.copyWith(color: t.textSecondary),
          ),
        ),
      for (final FriendDuelTeamDto team in data.teams)
        _team(context, data, team, teamOf, size),
      const SizedBox(height: AppSpacing.md),
      if (!full) const Text(friendDuelStartNeedsFull),
      FilledButton(
        key: const Key('duel.dist.start'),
        onPressed: _busy || !full ? null : () => _start(unbalanced: unbalanced),
        child: const Text(friendDuelStartButton),
      ),
    ];
  }

  Widget _team(
    BuildContext context,
    FriendDuelSheetDto data,
    FriendDuelTeamDto team,
    Map<String, String?> teamOf,
    int size,
  ) {
    final AppTokens t = context.tokens;
    final List<FriendDuelMemberDto> players = <FriendDuelMemberDto>[
      for (final FriendDuelMemberDto m in data.members)
        if (m.teamId == team.id) m,
    ];
    final bool room = players.length < size;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) =>
          !_busy && room && teamOf[d.data] != team.id,
      onAcceptWithDetails: (d) => _move(d.data, team.id),
      builder: (context, over, rejected) => Card(
        color: over.isEmpty ? null : t.surfaceHigh,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              InkWell(
                key: Key('duel.dist.head.${team.id}'),
                onTap: () {
                  final String? picked = _picked;
                  if (picked == null || teamOf[picked] == team.id) return;
                  if (room) {
                    _move(picked, team.id);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text(friendDuelPickToSwap)),
                    );
                  }
                },
                child: Text(
                  '${team.name} (${players.length} من $size)',
                  style: context.text.titleSmall?.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (final FriendDuelMemberDto m in players)
                _player(context, m, team, teamOf),
            ],
          ),
        ),
      ),
    );
  }

  /// A leader never moves; any other player is dragged or tapped.
  Widget _player(
    BuildContext context,
    FriendDuelMemberDto member,
    FriendDuelTeamDto team,
    Map<String, String?> teamOf,
  ) {
    final AppTokens t = context.tokens;
    final String id = member.userId;
    final bool leader = id == team.leaderId;
    final String name = h2hNameOf(member.displayName);
    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Icon(leader ? Icons.star_outline : Icons.drag_indicator),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              leader ? '$name (المدرب)' : name,
              style: context.text.bodyMedium?.copyWith(color: t.textPrimary),
            ),
          ),
        ],
      ),
    );
    if (leader) {
      return KeyedSubtree(key: Key('duel.dist.player.$id'), child: row);
    }
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => !_busy && teamOf[d.data] != team.id,
      onAcceptWithDetails: (d) => _move(d.data, team.id, swapWith: id),
      builder: (context, over, rejected) => LongPressDraggable<String>(
        data: id,
        maxSimultaneousDrags: _busy ? 0 : 1,
        feedback: Material(
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(name),
          ),
        ),
        child: InkWell(
          key: Key('duel.dist.player.$id'),
          onTap: () {
            final String? picked = _picked;
            if (picked != null && teamOf[picked] != team.id) {
              _move(picked, team.id, swapWith: id);
            } else {
              setState(() => _picked = picked == id ? null : id);
            }
          },
          child: ColoredBox(
            color: _picked == id || over.isNotEmpty
                ? t.surfaceHigh
                : Colors.transparent,
            child: row,
          ),
        ),
      ),
    );
  }
}
