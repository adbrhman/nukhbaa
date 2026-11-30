/// The admin's tab "الغائبون" of the head-to-head dashboard (NK388, decided
/// by the owner on 2026-11-30): one open group that plays no round, kept
/// apart from the groups that play, of the players who left their seat for
/// absence and have not come back, and of the accounts registered a week
/// ago or more that never made a prediction. Its size is the point: the
/// page counts each kind and lists them, the longest first. Every rule is
/// the server's.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/providers.dart';
import '../../../h2h/h2h_texts.dart';
import '../../widgets/admin_ui_kit.dart';
import 'h2h_admin_section.dart';

/// `GET /admin/h2h/inactive`.
final adminH2hInactiveProvider = FutureProvider.autoDispose<H2hInactiveListDto>(
  (ref) async {
    return switch (await ref.watch(adminApiProvider).h2hInactive()) {
      Ok<H2hInactiveListDto>(:final value) => value,
      Err<H2hInactiveListDto>(:final error) => throw error,
    };
  },
);

/// Whole days in words: `اليوم`, `يوم واحد`, `يومان`, `5 أيام`, `12 يومًا`.
String h2hDaysWords(int days) {
  if (days <= 0) return 'اليوم';
  if (days == 1) return 'يوم واحد';
  if (days == 2) return 'يومان';
  if (days <= 10) return '$days أيام';
  return '$days يومًا';
}

/// A row's line under the name: why he is here, and for how long.
String h2hInactiveLine(H2hInactivePlayerDto player) => player.kind == 'absent'
    ? 'آخر توقّع منذ ${h2hDaysWords(player.days)}'
    : 'سجّل منذ ${h2hDaysWords(player.days)} ولم يتوقّع';

/// The tab itself.
class H2hAdminInactiveTab extends ConsumerWidget {
  /// Creates the tab under [header].
  const H2hAdminInactiveTab({super.key, required this.header});

  /// The dashboard's header, drawn first in the list.
  final List<Widget> header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<H2hInactiveListDto> list = ref.watch(
      adminH2hInactiveProvider,
    );
    return ListView(
      key: const Key('admin.h2h.inactive.list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: <Widget>[
        ...header,
        ...list.when<List<Widget>>(
          loading: () => const <Widget>[
            Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (Object error, _) => <Widget>[
            Text(
              error is AppError
                  ? h2hAdminErrorMessage(error)
                  : 'تعذّر تحميل الغائبين',
              key: const Key('admin.h2h.inactive.error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: TextButton(
                onPressed: () => ref.invalidate(adminH2hInactiveProvider),
                child: const Text('إعادة المحاولة'),
              ),
            ),
          ],
          data: (H2hInactiveListDto data) => _body(context, data),
        ),
      ],
    );
  }

  List<Widget> _body(BuildContext context, H2hInactiveListDto data) {
    final TextStyle? muted = context.text.bodySmall?.copyWith(
      color: context.tokens.textMuted,
    );
    return <Widget>[
      AdminCard(
        key: const Key('admin.h2h.inactive.counts'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'الغائبون وسجّل ولم يتوقّع',
              style: context.text.titleSmall?.copyWith(
                color: context.tokens.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'غائبون تركوا مقاعدهم: ${data.absentCount}',
              key: const Key('admin.h2h.inactive.absent'),
              style: muted,
            ),
            Text(
              'سجّلوا منذ أسبوع فأكثر ولم يتوقّعوا: '
              '${data.neverPredictedCount}',
              key: const Key('admin.h2h.inactive.never'),
              style: muted,
            ),
            Text(
              'مجموعة واحدة لا تُلعب فيها جولات. الغائب يعود إلى مجموعة '
              'تلعب عند أول توقّع له، واللاعب الجديد لا يدخلها.',
              style: muted,
            ),
          ],
        ),
      ),
      if (data.players.isEmpty)
        const AdminEmptyState(
          key: Key('admin.h2h.inactive.empty'),
          icon: Icons.check_circle_outline,
          title: 'لا أحد هنا الآن',
        ),
      for (final H2hInactivePlayerDto p in data.players)
        AdminCard(
          key: Key('admin.h2h.inactive.${p.userId}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                (p.displayName ?? '').isEmpty ? h2hUnnamed : p.displayName!,
                style: context.text.bodyMedium?.copyWith(
                  color: context.tokens.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(h2hInactiveLine(p), style: muted),
            ],
          ),
        ),
    ];
  }
}
