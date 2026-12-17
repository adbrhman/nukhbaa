/// friends-duels-plan.md, fdl25; NKfrc01: in place of the old entry and
/// sheet, a tab of the league's own): the rooms of one league, newest
/// first as the server sends them. The server decides who sees a room.
/// With the `friend_duels` switch off the read is refused and the tab is
/// not drawn, so the league's board is exactly what it was.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/app_radius.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

// NKfdl25
/// The button that starts a room (the create screen is fdl26).
const String _createLabel = 'غرفة جديدة';

/// What a player is told of a room they sit in.
const String _memberLabel = 'أنت فيها';

/// The retry button of a failed read.
const String _retryLabel = 'أعد المحاولة';

/// The count of rooms in words: `لا غرف`, `غرفة واحدة`, `غرفتان`, `3 غرف`,
/// `11 غرفة`.
String friendDuelsCountLabel(int count) {
  if (count <= 0) return 'لا غرف';
  if (count == 1) return 'غرفة واحدة';
  if (count == 2) return 'غرفتان';
  return count <= 10 ? '$count غرف' : '$count غرفة';
}

/// The rooms of a league, newest first as the server sends them (NKfrc01:
/// a tab of the league's own): loading, the failure in words with a retry,
/// an empty message, or a row per room.
class FriendDuelsList extends ConsumerWidget {
  /// Creates the list of the league [groupId].
  const FriendDuelsList({
    required this.groupId,
    required this.keyPrefix,
    this.onOpen,
    this.onCreate,
    this.embedded = false,
    super.key,
  });

  /// The league whose rooms are listed.
  final String groupId;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// Opens a room; with null a row has no tap.
  final void Function(FriendDuelDto duel)? onOpen;

  /// Starts a room; with null there is no create button.
  final VoidCallback? onCreate;

  /// True inside a page that scrolls: the rows take their own height and
  /// the page does the scrolling.
  final bool embedded;

  Widget _fill({required Widget child}) =>
      embedded ? child : Expanded(child: child);

  Widget _pullable(WidgetRef ref, Widget child) => embedded
      ? child
      : RefreshIndicator(onRefresh: () => _refresh(ref), child: child);

  ScrollPhysics get _physics => embedded
      ? const NeverScrollableScrollPhysics()
      : const AlwaysScrollableScrollPhysics();

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(friendDuelsProvider(groupId));
    try {
      await ref.read(friendDuelsProvider(groupId).future);
    } on Object {
      // The list draws the failure itself.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final VoidCallback? create = onCreate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      friendDuelsTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (create != null) ...<Widget>[
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      key: Key('$keyPrefix.duels.create'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: create,
                      child: const Text(_createLabel),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              // NKfrc01: what the section is, under its name.
              Text(
                friendDuelsSectionHint,
                key: Key('$keyPrefix.duels.hint'),
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
        _fill(
          child: ref
              .watch(friendDuelsProvider(groupId))
              .when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          friendDuelErrorMessage(
                            ErrorPresenter.asAppError(error),
                          ),
                          key: Key('$keyPrefix.duels.error'),
                          textAlign: TextAlign.center,
                          style: context.text.bodyMedium?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        TextButton(
                          key: Key('$keyPrefix.duels.retry'),
                          onPressed: () =>
                              ref.invalidate(friendDuelsProvider(groupId)),
                          child: const Text(_retryLabel),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (list) => _pullable(
                  ref,
                  list.duels.isEmpty
                      ? ListView(
                          key: Key('$keyPrefix.duels.list'),
                          shrinkWrap: embedded,
                          physics: _physics,
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          children: <Widget>[
                            Text(
                              friendDuelsEmpty,
                              key: Key('$keyPrefix.duels.empty'),
                              textAlign: TextAlign.center,
                              style: context.text.bodyMedium?.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          key: Key('$keyPrefix.duels.list'),
                          shrinkWrap: embedded,
                          physics: _physics,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.xs,
                          ),
                          itemCount: list.duels.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (context, index) {
                            final FriendDuelDto duel = list.duels[index];
                            final void Function(FriendDuelDto)? open = onOpen;
                            return _RoomRow(
                              duel: duel,
                              rowKey: Key('$keyPrefix.duels.room.${duel.id}'),
                              onOpen: open == null ? null : () => open(duel),
                            );
                          },
                        ),
                ),
              ),
        ),
      ],
    );
  }
}

/// A room as a row: its name, where it stands, and the champion once it is
/// over. Every line may wrap, so the row grows with large text.
class _RoomRow extends StatelessWidget {
  const _RoomRow({required this.duel, required this.rowKey, this.onOpen});

  final FriendDuelDto duel;
  final Key rowKey;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final List<String> facts = <String>[
      friendDuelStatusLabel(duel.status, suspended: duel.suspended),
      if (duel.status == 'gathering')
        friendDuelSeatsLabel(duel.memberCount, duel.size),
      if (duel.creatorName.isNotEmpty) 'أنشأها ${duel.creatorName}',
      if (duel.isMember) _memberLabel,
    ];
    final String? champion = duel.championName;
    return Material(
      color: tokens.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.brCard,
        side: BorderSide(color: tokens.border),
      ),
      child: InkWell(
        key: rowKey,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                duel.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.titleSmall?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                facts.join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              if (champion != null && champion.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.emoji_events_rounded,
                        size: 16,
                        color: tokens.gold,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          '${friendDuelChampionLabel(duel.name)}: $champion',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.labelMedium?.copyWith(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
