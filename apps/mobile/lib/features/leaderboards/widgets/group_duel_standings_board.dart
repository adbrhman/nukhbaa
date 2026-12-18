/// The standings of one cycle of a `duels` group (sqd08e): one line per
/// member of the cycle's frozen roster, ranked by the server from the stored
/// results -- league points (3 for a win, 1 for a draw), then wins, then
/// daily points -- with the cycle's own line above saying how far it has
/// come.
///
/// The server owns every rule and every number; this only draws what it
/// returned. A cycle that does not exist is a line of its own, never an
/// error.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/error/error_presenter.dart';
import '../../admin/screens/sections/hidden_accounts_section.dart'
    show isOwnerAdminSession;
import '../../admin/widgets/player_export_button.dart' show exportPlayerFile;
import '../../auth/session_controller.dart';
import '../group_duel_providers.dart';
import '../group_duel_texts.dart';

/// The standings of [cycleNo] (the newest when null) of [groupId].
class GroupDuelStandingsBoard extends ConsumerWidget {
  /// Creates the board.
  const GroupDuelStandingsBoard({
    required this.groupId,
    required this.keyPrefix,
    this.cycleNo,
    this.myUserId,
    this.embedded = false, // NKsqd10j9
    super.key,
  });

  /// The group whose cycle is shown.
  final String groupId;

  /// The widget-test key namespace.
  final String keyPrefix;

  /// The cycle to show; null means the newest.
  final int? cycleNo;

  /// The signed-in user's id, so their line is marked.
  final String? myUserId;

  // NKsqd10k1
  /// True inside a parent that scrolls: the lines take their own height.
  final bool embedded;

  Widget _lines({required Key key, required List<Widget> children}) {
    const EdgeInsets padding = EdgeInsets.symmetric(vertical: AppSpacing.sm);
    if (!embedded) {
      return ListView(key: key, padding: padding, children: children);
    }
    return Padding(
      padding: padding,
      child: Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String k = keyPrefix;
    final GroupDuelStandingsKey key = (groupId: groupId, cycleNo: cycleNo);
    final AsyncValue<GroupDuelStandingsDto?> standings = ref.watch(
      groupDuelStandingsProvider(key),
    );
    return standings.when(
      skipLoadingOnRefresh: false,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: TextButton(
          key: Key('$k.retry'),
          onPressed: () => ref.invalidate(groupDuelStandingsProvider(key)),
          child: Text(groupDuelErrorMessage(ErrorPresenter.asAppError(error))),
        ),
      ),
      data: (GroupDuelStandingsDto? value) => value == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  groupDuelStandingsNone,
                  key: Key('$k.empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.tokens.textSecondary),
                ),
              ),
            )
          // NKsqd10k2
          : _lines(
              key: Key('$k.list'),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Text(
                    value.isComplete
                        ? '${groupDuelCycleLine(value.cycleNo, value.settledDays, value.daysInCycle)} · $groupDuelCycleComplete'
                        : groupDuelCycleLine(
                            value.cycleNo,
                            value.settledDays,
                            value.daysInCycle,
                          ),
                    key: Key('$k.cycle'),
                    style: context.text.bodySmall?.copyWith(
                      color: context.tokens.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: Text(
                    groupDuelStandingsLegend, // NKsqd12
                    key: Key('$k.legend'),
                    style: context.text.bodySmall?.copyWith(
                      color: context.tokens.textSecondary,
                    ),
                  ),
                ),
                for (final GroupDuelStandingRowDto row in value.rows)
                  _StandingRow(
                    keyPrefix: k,
                    row: row,
                    mine: myUserId != null && row.userId == myUserId,
                    // NKsqd13
                    shared:
                        value.rows
                            .where(
                              (GroupDuelStandingRowDto other) =>
                                  other.rank == row.rank,
                            )
                            .length >
                        1,
                  ),
              ],
            ),
    );
  }
}

/// One member's line: the place, the name, the record and the league points.
class _StandingRow extends StatelessWidget {
  const _StandingRow({
    required this.keyPrefix,
    required this.row,
    required this.mine,
    required this.shared,
  });

  final String keyPrefix;
  final GroupDuelStandingRowDto row;
  final bool mine;

  /// True when another member holds the same place.
  final bool shared;

  /// The owner's tap on a line (NK430c): the export sheet of this member,
  /// keyed by the account id the standings carry. A non-owner's tap does
  /// nothing, and the route refuses him anyway.
  void _exportIfOwner(BuildContext context) {
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    if (!isOwnerAdminSession(container.read(sessionControllerProvider).value)) {
      return;
    }
    unawaited(
      exportPlayerFile(
        context,
        container: container,
        id: row.userId,
        byParticipant: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String k = keyPrefix;
    final String? lastLine = groupDuelLastDuelLabel(row.lastDuel); // NKsqd16
    // NKsqd10r3: one sentence for a screen reader instead of five pieces.
    final String spoken =
        'المركز ${row.rank}${shared ? ' ($groupDuelSharedRank)' : ''}، ${groupDuelMemberName(row.name)}${mine ? ' (أنت)' : ''}، '
        'فوز ${row.wins}، تعادل ${row.draws}، خسارة ${row.losses}، '
        'نقاط الدوري ${row.leaguePoints}، نقاط المباريات ${row.pointsFor}'
        '${lastLine == null ? '' : '، $lastLine'}';
    final Widget line = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Material(
        color: mine ? tokens.surfaceElevated : tokens.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.brCard,
          side: BorderSide(color: mine ? tokens.primaryText : tokens.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: 40,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${row.rank}',
                      key: Key('$k.item.${row.userId}.rank'),
                      style: context.text.titleMedium?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (shared)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          groupDuelSharedRank,
                          key: Key('$k.item.${row.userId}.sharedRank'),
                          style: context.text.labelSmall?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      // NKsqd10r7
                      groupDuelMemberName(row.name),
                      key: Key('$k.item.${row.userId}.name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      groupDuelRecordLabel(row.wins, row.draws, row.losses),
                      key: Key('$k.item.${row.userId}.record'),
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                    if (lastLine != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        lastLine,
                        key: Key('$k.item.${row.userId}.lastDuel'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '${row.leaguePoints}',
                          key: Key('$k.item.${row.userId}.points'),
                          style: context.text.titleMedium?.copyWith(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            groupDuelLeagueUnit,
                            key: Key('$k.item.${row.userId}.pointsUnit'),
                            style: context.text.bodySmall?.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      groupDuelMatchPointsLabel(row.pointsFor),
                      key: Key('$k.item.${row.userId}.pointsFor'),
                      textAlign: TextAlign.end,
                      style: context.text.bodySmall?.copyWith(
                        color: tokens.textSecondary,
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
    return Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _exportIfOwner(context),
        child: line,
      ),
    );
  }
}
