/// The admin dashboard's view of frame smoothness across every device
/// (migration 0070, `GET /admin/frame-stats`).
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/format/arabic_count.dart';
import '../admin_providers.dart';
import 'admin_ui_kit.dart';

/// Share of slow frames under which the app reads as smooth.
const double _smoothBelow = 5;

/// Share of slow frames from which it reads as janky.
const double _jankyFrom = 15;

/// A build is compared only with this much behind it on one platform, so
/// one player's bad evening is not read as a regression.
const int _compareMinSessions = 10;
const int _compareMinUsers = 3;

/// The rise in slow frames that counts as a regression, in tenths of a
/// percentage point (3 points).
const int _regressionTenths = 30;

/// Smoothness over the last week: the share of slow and frozen frames, the
/// slowest frame, how many sessions and players it rests on, and the same
/// per build and platform (a phone and the web do not draw alike), newest
/// first, so a regression shows against the build that brought it; and
/// the device models that suffer most, each only once
/// several players report it (migration 0071).
class AdminFrameStatsCard extends ConsumerWidget {
  /// Creates the card.
  const AdminFrameStatsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final AsyncValue<AdminFrameStatsDto> stats = ref.watch(
      adminFrameStatsProvider,
    );
    return AdminCard(
      key: const Key('admin.frameStats'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.speed_rounded, color: t.primaryText),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'سلاسة التطبيق',
                  style: context.text.titleSmall?.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          switch (stats) {
            AsyncData(:final value) => _Body(stats: value),
            AsyncError() => Text(
              'تعذّر تحميل قياس السلاسة',
              key: const Key('admin.frameStats.error'),
              style: context.text.bodySmall?.copyWith(color: t.errorText),
            ),
            _ => const LinearProgressIndicator(),
          },
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.stats});

  final AdminFrameStatsDto stats;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final FrameTotalsDto all = stats.overall;
    final TextStyle? muted = context.text.bodySmall?.copyWith(
      color: t.textMuted,
    );
    if (all.frames == 0) {
      return Text(
        'لا تقارير في آخر ${stats.windowDays} أيام بعد. تصل التقارير حين '
        'يغادر المستخدمون التطبيق بعد التحديث.',
        key: const Key('admin.frameStats.empty'),
        style: muted,
      );
    }
    // Text shades: the verdict is a number read on the card (CA-08).
    Color verdict(double slow) => slow < _smoothBelow
        ? t.successText
        : (slow >= _jankyFrom ? t.errorText : t.textPrimary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_percent(all.slowPercent)} إطارات بطيئة',
          key: const Key('admin.frameStats.slow'),
          style: context.text.headlineSmall?.copyWith(
            color: verdict(all.slowPercent),
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'متجمّدة ${_percent(all.frozenPercent)} • أبطأ إطار '
          '${_ltr('${all.worstFrameMs} ms')}',
          style: context.text.bodyMedium?.copyWith(color: t.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${arabicCount(all.reports, ArabicNoun.sessions)} من '
          '${arabicCount(all.users, ArabicNoun.usersAfterPreposition)} • آخر '
          '${stats.windowDays} أيام',
          style: muted,
        ),
        for (final (FrameTotalsDto now, FrameTotalsDto before) in _regressions(
          stats.builds,
        )) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            key: Key('admin.frameStats.regression.${now.platform}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, color: t.errorText),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'تراجعت السلاسة (${_ltr(now.platform ?? '—')}): '
                  '${_percent(now.slowPercent)} إطارات بطيئة في '
                  '${_ltr(now.build ?? '—')}، مقابل '
                  '${_percent(before.slowPercent)} في '
                  '${_ltr(before.build ?? '—')}',
                  style: context.text.bodySmall?.copyWith(color: t.errorText),
                ),
              ),
            ],
          ),
        ],
        if (stats.devices.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'أكثر الأجهزة معاناة',
            style: context.text.labelLarge?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final DeviceTotalsDto d in stats.devices)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                key: Key('admin.frameStats.device.${d.deviceModel}'),
                children: [
                  Expanded(
                    child: _Label(
                      d.deviceModel,
                      style: context.text.bodySmall?.copyWith(
                        color: t.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    _percent(d.slowPercent),
                    style: context.text.labelMedium?.copyWith(
                      color: verdict(d.slowPercent),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text(arabicCount(d.users, ArabicNoun.users), style: muted),
                ],
              ),
            ),
        ],
        if (stats.builds.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          for (final FrameTotalsDto b in stats.builds)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                key: Key(_buildKey(b)),
                children: [
                  Expanded(child: _Label(_buildLabel(b), style: muted)),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    _percent(b.slowPercent),
                    style: context.text.labelMedium?.copyWith(
                      color: verdict(b.slowPercent),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text('${b.reports} جلسة', style: muted),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// For each platform, the newest build against the one released before it,
/// where the newer one draws clearly more slow frames. [builds] come newest
/// release first; a build with too little behind it is passed over.
List<(FrameTotalsDto, FrameTotalsDto)> _regressions(
  List<FrameTotalsDto> builds,
) {
  final Map<String?, List<FrameTotalsDto>> byPlatform = {};
  for (final FrameTotalsDto b in builds) {
    if (b.reports >= _compareMinSessions && b.users >= _compareMinUsers) {
      (byPlatform[b.platform] ??= []).add(b);
    }
  }
  return [
    for (final List<FrameTotalsDto> rows in byPlatform.values)
      if (rows.length > 1 &&
          ((rows[0].slowPercent - rows[1].slowPercent) * 10).round() >=
              _regressionTenths)
        (rows[0], rows[1]),
  ];
}

/// A Latin label -- a build sha, a device model -- read left to right but
/// placed at the start of the row in either reading direction, clear of
/// the figures beside it.
class _Label extends StatelessWidget {
  const _Label(this.text, {required this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text,
        textDirection: TextDirection.ltr,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

/// Wraps [text] in a left-to-right isolate (U+2066 ... U+2069), so a
/// figure with its unit -- `0%`, `77 ms` -- keeps its order inside an
/// Arabic sentence instead of reading `%0` or `ms 77`.
String _ltr(String text) => '\u2066$text\u2069';

String _percent(double value) {
  final String text = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();
  return _ltr('$text%');
}

/// A build's line: its sha, and the platform when the row is one
/// platform's (`34eed55 · android`).
String _buildLabel(FrameTotalsDto b) {
  final String sha = b.build ?? '—';
  final String? platform = b.platform;
  return platform == null ? sha : '$sha · $platform';
}

/// The row's key: the build alone, or the build and its platform.
String _buildKey(FrameTotalsDto b) => b.platform == null
    ? 'admin.frameStats.build.${b.build}'
    : 'admin.frameStats.build.${b.build}.${b.platform}';
