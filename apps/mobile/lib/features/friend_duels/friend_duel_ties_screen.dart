/// The two-leg knockout of a team room: every tie by stage, the newest stage
/// first, with its totals and legs. Read only: the server draws, adds up and
/// decides (two-leg-duels-plan.md, tlg11).
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../h2h/widgets/h2h_parts.dart' show H2hSectionTitle;
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

// NKtlg11
/// The ties page of the room [duelId] of the league [groupId].
class FriendDuelTiesScreen extends ConsumerWidget {
  /// Creates the page.
  const FriendDuelTiesScreen({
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
    // The ties name teams by id; the room's page names them.
    final Map<String, String> names = <String, String>{
      for (final FriendDuelTeamDto team
          in ref.watch(friendDuelProvider(key)).value?.teams ??
              const <FriendDuelTeamDto>[])
        team.id: team.name,
    };
    return Scaffold(
      appBar: AppBar(title: const Text(friendDuelTiesTitle)),
      body: ref
          .watch(friendDuelTiesProvider(key))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      friendDuelErrorMessage(ErrorPresenter.asAppError(error)),
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      key: const Key('duel.ties.retry'),
                      onPressed: () =>
                          ref.invalidate(friendDuelTiesProvider(key)),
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
                  await ref.read(friendDuelTiesProvider(key).future);
                } on Object {
                  // The page draws the failure itself.
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                children: _sections(data, names),
              ),
            ),
          ),
    );
  }

  List<Widget> _sections(FriendDuelTiesDto data, Map<String, String> names) {
    if (data.ties.isEmpty) {
      return const <Widget>[Text(friendDuelTiesEmpty)];
    }
    final List<int> stages = <int>{
      for (final FriendDuelTieDto tie in data.ties) tie.stage,
    }.toList()..sort((a, b) => b.compareTo(a));
    return <Widget>[
      const Text(friendDuelTiesHowTo),
      const SizedBox(height: AppSpacing.lg),
      for (final int stage in stages) ...<Widget>[
        H2hSectionTitle(text: friendDuelStageLabel(stage, data.stageCount)),
        const SizedBox(height: AppSpacing.sm),
        for (final FriendDuelTieDto tie in data.ties)
          if (tie.stage == stage) _TieCard(tie: tie, names: names),
        const SizedBox(height: AppSpacing.lg),
      ],
    ];
  }
}

/// One tie: its teams with their totals, then leg by leg.
class _TieCard extends StatelessWidget {
  const _TieCard({required this.tie, required this.names});

  final FriendDuelTieDto tie;
  final Map<String, String> names;

  String _name(String id) => names[id] ?? '-';

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final TextStyle? soft = context.text.bodySmall?.copyWith(
      color: t.textSecondary,
    );
    final TextStyle? body = context.text.bodyMedium?.copyWith(
      color: t.textPrimary,
    );
    final String? second = tie.secondTeamId;
    final String outcome = friendDuelTieOutcomeLabel(tie.decidedBy);
    return Card(
      key: Key('duel.tie.${tie.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _side(
              context,
              tie.firstTeamId,
              second == null ? null : tie.firstTotal,
            ),
            if (second != null) _side(context, second, tie.secondTotal),
            if (second != null)
              for (final FriendDuelTieLegDto leg in tie.legs) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  friendDuelLegHead(
                    leg.legNo,
                    leg.round,
                    leg.hostTeamId == null ? null : _name(leg.hostTeamId!),
                  ),
                  style: soft,
                ),
                Text(
                  leg.firstPoints == null || leg.secondPoints == null
                      ? friendDuelLegPending
                      : '${_name(tie.firstTeamId)} ${leg.firstPoints}، '
                            '${_name(second)} ${leg.secondPoints}',
                  style: body,
                ),
              ],
            if (outcome.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(outcome, style: soft),
            ],
          ],
        ),
      ),
    );
  }

  Widget _side(BuildContext context, String teamId, int? total) {
    final AppTokens t = context.tokens;
    final bool won = tie.winnerTeamId == teamId;
    final TextStyle? style = context.text.titleSmall?.copyWith(
      color: t.textPrimary,
      fontWeight: won ? FontWeight.w800 : FontWeight.w500,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(_name(teamId), style: style)),
          if (won)
            Icon(
              Icons.check_circle,
              color: t.successText,
              semanticLabel: friendDuelQualified,
            ),
          if (total != null) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            Text('$total', style: style),
          ],
        ],
      ),
    );
  }
}
