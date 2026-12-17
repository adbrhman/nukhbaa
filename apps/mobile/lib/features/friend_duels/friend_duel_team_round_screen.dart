/// One round of a team room: its fixtures, the reader's pick, and those of
/// his teammates and of the opposing team, sent by the server once a fixture
/// has kicked off. Read only.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../h2h/h2h_round_screen.dart' show h2hFixtureTile;
import '../h2h/h2h_texts.dart' show h2hScoreline;
import '../h2h/widgets/h2h_parts.dart' show H2hStatusChip, h2hNameOf;
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

// NKtmd11d
/// The page of round [round] of one team room.
class FriendDuelTeamRoundScreen extends ConsumerWidget {
  /// Creates the page.
  const FriendDuelTeamRoundScreen({
    required this.groupId,
    required this.duelId,
    required this.round,
    this.isFinal = false,
    this.title,
    super.key,
  });

  /// The league of the room.
  final String groupId;

  /// The room.
  final String duelId;

  /// The round's number.
  final int round;

  /// Whether this round is the room's final.
  final bool isFinal;

  // NKtlg11b3
  /// The page's title when the room's ties name the round; else it is
  /// the final's or the round's number.
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens t = context.tokens;
    final FriendDuelRoundKey key = (
      groupId: groupId,
      duelId: duelId,
      round: round,
    );
    // The round names teams and players by id; the room's page names them.
    final FriendDuelSheetDto? room = ref
        .watch(friendDuelProvider((groupId: groupId, duelId: duelId)))
        .value;
    final Map<String, String> names = <String, String>{
      for (final FriendDuelMemberDto m
          in room?.members ?? const <FriendDuelMemberDto>[])
        m.userId: m.displayName,
      for (final FriendDuelTeamDto team
          in room?.teams ?? const <FriendDuelTeamDto>[])
        team.id: team.name,
    };
    final TextStyle? soft = context.text.bodySmall?.copyWith(
      color: t.textSecondary,
    );
    const Widget gap = SizedBox(height: AppSpacing.sm);
    return Scaffold(
      appBar: AppBar(
        title: Text(title ?? (isFinal ? 'النهائي' : 'الجولة $round')),
      ),
      body: ref
          .watch(friendDuelTeamRoundProvider(key))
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
                      onPressed: () =>
                          ref.invalidate(friendDuelTeamRoundProvider(key)),
                      child: const Text('أعد المحاولة'),
                    ),
                  ],
                ),
              ),
            ),
            data: (data) => RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(friendDuelTeamRoundProvider(key));
                try {
                  await ref.read(friendDuelTeamRoundProvider(key).future);
                } on Object {
                  // The page draws the failure itself.
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                children: <Widget>[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: H2hStatusChip(status: data.status),
                  ),
                  gap,
                  if (data.opponentHidden || data.opponentTeamId != null)
                    Text(
                      data.opponentHidden
                          ? 'الفريق الخصم سري حتى يُكشف.'
                          : 'ضد ${h2hNameOf(names[data.opponentTeamId])}',
                      style: context.text.titleMedium?.copyWith(
                        color: t.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  gap,
                  Text(friendDuelTeamRoundHint, style: soft),
                  if (data.fixtures.any((f) => f.picksHidden))
                    Text(
                      'توقعات زملائك وخصومك في كل مباراة تظهر عند انطلاقها.',
                      key: const Key('duel.round.hiddenNote'),
                      style: soft,
                    ),
                  gap,
                  if (data.fixtures.isEmpty)
                    Text('لا مباريات في هذه الجولة.', style: soft),
                  for (final FriendDuelTeamRoundFixtureDto f
                      in data.fixtures) ...<Widget>[
                    MergeSemantics(
                      child: h2hFixtureTile(
                        H2hRoundFixtureDto(
                          fixtureId: f.fixtureId,
                          homeTeam: f.homeTeam,
                          awayTeam: f.awayTeam,
                          homeTeamId: f.homeTeamId,
                          awayTeamId: f.awayTeamId,
                          kickoffAt: f.kickoffAt,
                          state: f.state,
                          homeGoals: f.homeGoals,
                          awayGoals: f.awayGoals,
                          mine: f.mine,
                          theirsHidden: false,
                        ),
                        // The reader's box only: the others are listed below.
                        alone: true,
                        secret: false,
                      ),
                    ),
                    for (final FriendDuelPlayerPickDto p in f.picks)
                      Padding(
                        key: Key('duel.pick.${f.fixtureId}.${p.userId}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.xs,
                        ),
                        // A wrap, not a row: at large text the name and the pick
                        // fall onto two lines instead of running past the edge.
                        child: SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: <Widget>[
                              Text(
                                '${h2hNameOf(names[p.userId])}'
                                '${data.opponentIds.contains(p.userId) ? ' (الخصم)' : ''}',
                                style: soft,
                              ),
                              Text(
                                '${h2hScoreline(p.pick.homeGoals, p.pick.awayGoals)}'
                                '${p.pick.isDouble ? ' (دبل)' : ''}',
                                style: context.text.bodyMedium?.copyWith(
                                  color: t.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    gap,
                  ],
                ],
              ),
            ),
          ),
    );
  }
}
