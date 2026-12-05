// NK420e_01
/// The weeks' record (script 420e): every crowned week, newest first, with
/// its champion's picture, name, points and accuracy.
///
/// The celebration on the Week tab lasts a day after the week ends; this
/// record is where the champion stays afterwards. It is the weeks' twin of
/// `champions_record_screen.dart` and reads the very list the celebration
/// reads (`weekChampionsProvider`): it ranks and decides nothing.
library;

import 'dart:typed_data';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/screen_views.dart';
import '../../core/design/app_radius.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/ui/app_error_state.dart';
import '../../core/ui/app_skeleton.dart';
import '../../core/ui/avatar_bytes_provider.dart';
import '../../l10n/app_localizations.dart';
import 'week_champions_providers.dart';
import 'week_keys.dart';
import 'widgets/champion_crown.dart';
import 'widgets/champion_spotlight.dart' show ChampionFramedPhoto;

/// Lists [weekChampionsProvider] one card per crowned week.
class WeekChampionsRecordScreen extends ConsumerWidget implements NamedScreen {
  @override
  String get screenName => ScreenNames.champions;

  /// Creates the record.
  const WeekChampionsRecordScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens t = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<WeekChampionsDto> champions = ref.watch(
      weekChampionsProvider,
    );
    return Scaffold(
      backgroundColor: t.background,
      appBar: AppBar(
        title: Text(
          l10n.weekChampionsRecordTitle,
          key: const Key('weeks.record.title'),
        ),
      ),
      body: champions.when(
        loading: () => const AppSkeletonCardList(
          key: Key('weeks.record.loading'),
          itemCount: 3,
          itemHeight: 96,
        ),
        error: (error, stackTrace) => AppErrorState(
          key: const Key('weeks.record.error'),
          message: l10n.championsLoadFailed,
          retryLabel: l10n.retry,
          onRetry: () => ref.invalidate(weekChampionsProvider),
        ),
        data: (list) {
          final List<WeekChampionDto> weeks = _newestFirst(list.champions);
          if (weeks.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  l10n.weekChampionsRecordEmpty,
                  key: const Key('weeks.record.empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.textSecondary),
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(weekChampionsProvider);
              try {
                await ref.read(weekChampionsProvider.future);
              } on Object {
                // A failed reload shows its error through the screen itself.
              }
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: weeks.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (context, index) =>
                  _WeekCard(champion: weeks[index]),
            ),
          );
        },
      ),
    );
  }
}

/// The crowned weeks, the newest Monday first. The key `YYYY-MM-DD` sorts as
/// dates do, so the order never depends on how the server listed them.
List<WeekChampionDto> _newestFirst(List<WeekChampionDto> champions) =>
    <WeekChampionDto>[...champions]..sort((a, b) => b.week.compareTo(a.week));

class _WeekCard extends ConsumerWidget {
  const _WeekCard({required this.champion});

  final WeekChampionDto champion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens t = context.tokens;
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String locale = Localizations.localeOf(context).toString();
    final WeekChampionDto c = champion;
    final int? accuracy = c.accuracyPercent;
    final String? path = c.photoUrl ?? c.avatarUrl;
    final Uint8List? bytes = path == null
        ? null
        : ref.watch(avatarBytesProvider(path)).value;
    return Container(
      key: Key('weeks.record.week.${c.week}'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: t.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const ChampionCrown(size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.weekChampionCongratsLine(
                    WeekKeys.rangeLabel(c.week, locale),
                  ),
                  key: Key('weeks.record.range.${c.week}'),
                  style: context.text.titleSmall?.copyWith(
                    color: t.gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            key: Key('weeks.record.champion.${c.week}.${c.userId}'),
            children: <Widget>[
              ChampionFramedPhoto(
                displayName: c.displayName,
                bytes: bytes,
                size: 52,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      c.displayName,
                      key: Key('weeks.record.name.${c.week}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium?.copyWith(
                        color: t.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      <String>[
                        l10n.pointsAbbreviated(c.points),
                        if (accuracy != null) l10n.boardAccuracyIs(accuracy),
                      ].join(' \u00b7 '),
                      key: Key('weeks.record.stats.${c.week}'),
                      style: context.text.labelMedium?.copyWith(
                        color: t.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
