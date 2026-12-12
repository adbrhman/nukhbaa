/// One round of a friend duel room: its fixtures, the reader's picks and the
/// opponent's, each shown once its fixture has kicked off. The server decides
/// what is hidden. Read only.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../h2h/h2h_round_screen.dart' show h2hFixtureTile;
import '../h2h/widgets/h2h_parts.dart' show H2hStatusChip, h2hNameOf;
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

// NKfdl27c
/// The page of round [round] of one room.
class FriendDuelRoundScreen extends ConsumerWidget {
  /// Creates the page.
  const FriendDuelRoundScreen({
    required this.groupId,
    required this.duelId,
    required this.round,
    this.isFinal = false,
    this.opponentName,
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

  /// The opponent as the room's page named them.
  final String? opponentName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens t = context.tokens;
    final FriendDuelRoundKey key = (
      groupId: groupId,
      duelId: duelId,
      round: round,
    );
    final TextStyle? soft = context.text.bodySmall?.copyWith(
      color: t.textSecondary,
    );
    const Widget gap = SizedBox(height: AppSpacing.sm);
    return Scaffold(
      appBar: AppBar(title: Text(isFinal ? 'النهائي' : 'الجولة $round')),
      body: ref
          .watch(friendDuelRoundProvider(key))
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
                      key: const Key('duel.round.retry'),
                      onPressed: () =>
                          ref.invalidate(friendDuelRoundProvider(key)),
                      child: const Text('أعد المحاولة'),
                    ),
                  ],
                ),
              ),
            ),
            data: (data) {
              final bool secret = data.opponentHidden;
              final bool alone = !secret && data.opponentUserId == null;
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(friendDuelRoundProvider(key));
                  try {
                    await ref.read(friendDuelRoundProvider(key).future);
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
                    if (!alone)
                      Text(
                        secret
                            ? 'خصمك سري حتى يُكشف.'
                            : 'ضد ${h2hNameOf(opponentName)}',
                        style: context.text.titleMedium?.copyWith(
                          color: t.textPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    if (data.fixtures.any(
                      (H2hRoundFixtureDto f) => f.theirsHidden,
                    ))
                      Text(
                        secret
                            ? 'تظهر توقعات خصمك بعد كشفه.'
                            : 'توقّع خصمك في كل مباراة يظهر عند انطلاقها.',
                        key: const Key('duel.round.hiddenNote'),
                        style: soft,
                      ),
                    gap,
                    if (data.fixtures.isEmpty)
                      Text('لا مباريات في هذه الجولة.', style: soft),
                    for (final H2hRoundFixtureDto f
                        in data.fixtures) ...<Widget>[
                      MergeSemantics(
                        child: h2hFixtureTile(f, alone: alone, secret: secret),
                      ),
                      gap,
                    ],
                  ],
                ),
              );
            },
          ),
    );
  }
}
