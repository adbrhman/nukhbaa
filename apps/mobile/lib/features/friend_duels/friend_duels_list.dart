/// The friend duel rooms inside the friends' league tab (docs/handoff/
/// friends-duels-plan.md, fdl25): a one-line entry under the league's header
/// that opens the league's rooms in a sheet. The server decides who sees a
/// room. With the `friend_duels` switch off the read is refused and the entry
/// is not drawn, so the league's board is exactly what it was.
library;

import 'dart:async';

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

/// Opens the rooms of [groupId] in a sheet. A tapped room or the create
/// button closes the sheet first, then calls [onOpen] or [onCreate]; a
/// callback left null draws no button and leaves the row without a tap.
Future<void> showFriendDuelsSheet(
  BuildContext context, {
  required String groupId,
  required String keyPrefix,
  void Function(FriendDuelDto duel)? onOpen,
  VoidCallback? onCreate,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (sheetContext) => FractionallySizedBox(
    heightFactor: 0.7,
    child: FriendDuelsList(
      groupId: groupId,
      keyPrefix: keyPrefix,
      onOpen: onOpen == null
          ? null
          : (duel) {
              Navigator.of(sheetContext).pop();
              onOpen(duel);
            },
      onCreate: onCreate == null
          ? null
          : () {
              Navigator.of(sheetContext).pop();
              onCreate();
            },
    ),
  ),
);

/// One row under the league's header: the rooms of [groupId] and how many
/// there are. It is drawn once the rooms are read. While they load, and when
/// the read is refused (the switch is off) or fails, nothing is drawn.
class FriendDuelsEntry extends ConsumerWidget {
  /// Creates the entry of the league [groupId].
  const FriendDuelsEntry({
    required this.groupId,
    required this.keyPrefix,
    this.onOpen,
    this.onCreate,
    super.key,
  });

  /// The league whose rooms are listed.
  final String groupId;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// Opens a room; null until the room screen exists (fdl27).
  final void Function(FriendDuelDto duel)? onOpen;

  /// Starts a room; null until the create screen exists (fdl26).
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FriendDuelListDto? list = ref
        .watch(friendDuelsProvider(groupId))
        .value;
    if (list == null) return const SizedBox.shrink();
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Material(
        color: tokens.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.brCard,
          side: BorderSide(color: tokens.border),
        ),
        child: InkWell(
          key: Key('$keyPrefix.duels'),
          onTap: () {
            // The rooms change while the board stays open: read them again
            // at each opening, the old list shown until the new one is in.
            ref.invalidate(friendDuelsProvider(groupId));
            unawaited(
              showFriendDuelsSheet(
                context,
                groupId: groupId,
                keyPrefix: keyPrefix,
                onOpen: onOpen,
                onCreate: onCreate,
              ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.emoji_events_outlined, color: tokens.primaryText),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      friendDuelsTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    friendDuelsCountLabel(list.duels.length),
                    key: Key('$keyPrefix.duels.count'),
                    style: context.text.labelMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  // `chevron_right` is mirrored by the reading direction:
                  // it points left in Arabic, the way forward.
                  Icon(Icons.chevron_right, color: tokens.textSecondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The rooms of a league, newest first as the server sends them: loading,
/// the failure in words with a retry, an empty message, or a row per room.
class FriendDuelsList extends ConsumerWidget {
  /// Creates the list of the league [groupId].
  const FriendDuelsList({
    required this.groupId,
    required this.keyPrefix,
    this.onOpen,
    this.onCreate,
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
          child: Row(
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
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: create,
                  child: const Text(_createLabel),
                ),
              ],
            ],
          ),
        ),
        Expanded(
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
                data: (list) => RefreshIndicator(
                  onRefresh: () => _refresh(ref),
                  child: list.duels.isEmpty
                      ? ListView(
                          key: Key('$keyPrefix.duels.list'),
                          physics: const AlwaysScrollableScrollPhysics(),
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
                          physics: const AlwaysScrollableScrollPhysics(),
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
