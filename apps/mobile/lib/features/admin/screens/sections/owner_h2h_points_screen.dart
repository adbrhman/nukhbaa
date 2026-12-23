/// NK452c: the league points the owner adds to players who moved for
/// absence (`/owner/h2h-points`). Owner only: the server answers anyone
/// else as a route that does not exist. An addition is never deleted; a
/// negative number takes points back.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/providers.dart';
import '../../../../core/ui/segmented_pills.dart';
import '../../../h2h/h2h_texts.dart';
import '../../widgets/admin_ui_kit.dart';

/// `GET /owner/h2h-points?month=`.
final ownerH2hPointsProvider = FutureProvider.autoDispose
    .family<H2hOwnerPointsDto, String>((ref, month) async {
      return switch (await ref
          .watch(adminApiProvider)
          .ownerH2hPoints(month: month)) {
        Ok<H2hOwnerPointsDto>(:final value) => value,
        Err<H2hOwnerPointsDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// The server takes no month before this one.
final DateTime _firstMonth = DateTime(2027);

String _monthKey(DateTime month) =>
    '${month.year}-${month.month.toString().padLeft(2, '0')}-01';

/// The sign stays on the left of the number inside Arabic text.
String _signed(int points) => '\u2066${points > 0 ? '+' : ''}$points\u2069';

/// A whole number typed with Latin or Arabic digits, or null.
int? _parsePoints(String text) {
  final String latin = text.trim().replaceAllMapped(
    RegExp('[\u0660-\u0669]'),
    (Match m) => '${m[0]!.codeUnitAt(0) - 0x0660}',
  );
  return int.tryParse(latin);
}

String _refusalText(AppError error) => switch (error.code) {
  'h2h.player_not_moved' => 'هذا اللاعب لم يُنقل في هذا الشهر.',
  'h2h.month_not_drawn' => 'قرعة هذا الشهر لم تتم بعد.',
  _ => ErrorPresenter.message(error),
};

typedef _Addition = ({int points, String reason});

/// The moved players of a month and the points added to them.
class OwnerH2hPointsScreen extends ConsumerStatefulWidget {
  /// Creates the screen; [today] stands in for the clock in tests.
  const OwnerH2hPointsScreen({super.key, this.today});

  /// The day the months are counted from, or null for now.
  final DateTime? today;

  @override
  ConsumerState<OwnerH2hPointsScreen> createState() =>
      _OwnerH2hPointsScreenState();
}

class _OwnerH2hPointsScreenState extends ConsumerState<OwnerH2hPointsScreen> {
  String? _picked;
  bool _busy = false;

  /// The month before this one and this one, none before January 2027.
  List<DateTime> get _months {
    final DateTime now = widget.today ?? DateTime.now();
    DateTime current = DateTime(now.year, now.month);
    if (current.isBefore(_firstMonth)) current = _firstMonth;
    final DateTime before = DateTime(current.year, current.month - 1);
    return <DateTime>[if (!before.isBefore(_firstMonth)) before, current];
  }

  Future<void> _add(
    String month,
    H2hOwnerPointsPlayerDto player,
    String name,
  ) async {
    final _Addition? addition = await showDialog<_Addition>(
      context: context,
      builder: (_) => _AddDialog(name: name),
    );
    if (addition == null || !mounted) return;
    setState(() => _busy = true);
    final Result<bool> result = await ref
        .read(adminApiProvider)
        .addOwnerH2hPoints(
          month: month,
          userId: player.userId,
          points: addition.points,
          reason: addition.reason,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    // Read again after a refusal too: a lost answer may still have added.
    ref.invalidate(ownerH2hPointsProvider(month));
    final String said = switch (result) {
      Ok<bool>(:final value) => value ? 'أُضيفت النقاط.' : 'لم تُضف النقاط.',
      Err<bool>(:final error) => _refusalText(error),
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(said)));
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final List<DateTime> months = _months;
    final List<String> keys = <String>[
      for (final DateTime m in months) _monthKey(m),
    ];
    final String month = keys.contains(_picked) ? _picked! : keys.last;
    final AsyncValue<H2hOwnerPointsDto> sheet = ref.watch(
      ownerH2hPointsProvider(month),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('نقاط المنقولين')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: <Widget>[
          Text(
            'لمن هبط أو صعد بسبب الغياب. تُحتسب في ترتيب دوري المواجهات '
            'فقط، لا في نقاط التوقعات.',
            style: context.text.bodySmall?.copyWith(color: t.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedPills(
            labels: <String>[for (final String k in keys) h2hMonthLabel(k)],
            selectedIndex: keys.indexOf(month),
            keyPrefix: 'owner.points.month',
            onSelected: (int i) => setState(() => _picked = keys[i]),
          ),
          const SizedBox(height: AppSpacing.md),
          sheet.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (Object e, _) => AdminCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    ErrorPresenter.messageOf(e),
                    key: const Key('owner.points.loadError'),
                    style: TextStyle(color: t.errorText),
                  ),
                  TextButton(
                    key: const Key('owner.points.retry'),
                    onPressed: () =>
                        ref.invalidate(ownerH2hPointsProvider(month)),
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
            data: (H2hOwnerPointsDto data) => data.players.isEmpty
                ? const AdminEmptyState(
                    icon: Icons.swap_vert_rounded,
                    title: 'لا لاعب منقول في هذا الشهر.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final H2hOwnerPointsPlayerDto p in data.players)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: _player(context, month, p, data.entries),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _player(
    BuildContext context,
    String month,
    H2hOwnerPointsPlayerDto player,
    List<H2hOwnerPointsEntryDto> entries,
  ) {
    final AppTokens t = context.tokens;
    final String name = player.displayName ?? player.email ?? player.userId;
    final List<H2hOwnerPointsEntryDto> mine = <H2hOwnerPointsEntryDto>[
      for (final H2hOwnerPointsEntryDto e in entries)
        if (e.userId == player.userId) e,
    ];
    final int total = mine.fold<int>(
      0,
      (int sum, H2hOwnerPointsEntryDto e) => sum + e.points,
    );
    final TextStyle? small = context.text.bodySmall?.copyWith(
      color: t.textSecondary,
    );
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            name,
            style: context.text.titleSmall?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (player.email != null && player.email != name)
            Text(player.email!, style: small),
          Text(
            'مجموع المضاف: ${_signed(total)}',
            key: Key('owner.points.total.${player.userId}'),
            style: small,
          ),
          for (final H2hOwnerPointsEntryDto e in mine)
            Text(
              '${_signed(e.points)} · ${e.reason} · '
              '${h2hDayLabel(e.createdAt.split('T').first)}',
              style: context.text.bodySmall?.copyWith(color: t.textPrimary),
            ),
          const SizedBox(height: AppSpacing.sm),
          AdminSecondaryButton(
            key: Key('owner.points.add.${player.userId}'),
            label: 'إضافة نقاط',
            semanticsLabel: 'إضافة نقاط: $name',
            onPressed: _busy
                ? null
                : () => unawaited(_add(month, player, name)),
          ),
        ],
      ),
    );
  }
}

class _AddDialog extends StatefulWidget {
  const _AddDialog({required this.name});

  final String name;

  @override
  State<_AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<_AddDialog> {
  final TextEditingController _points = TextEditingController();
  final TextEditingController _reason = TextEditingController();

  @override
  void dispose() {
    _points.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Zero stands for nothing typed: the server takes neither.
    final int points = _parsePoints(_points.text) ?? 0;
    final String reason = _reason.text.trim();
    // The server's bounds: a non-zero smallint and a reason.
    final bool ready =
        points != 0 && points.abs() <= 32767 && reason.isNotEmpty;
    return AlertDialog(
      title: Text('نقاط لـ ${widget.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('لا تُحذف الإضافة. للتصحيح أضف عدداً سالباً.'),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const Key('owner.points.dialog.points'),
              controller: _points,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'النقاط'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const Key('owner.points.dialog.reason'),
              controller: _reason,
              maxLength: 300,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'السبب (مطلوب)'),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('owner.points.dialog.cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('owner.points.dialog.confirm'),
          onPressed: ready
              ? () => Navigator.of(
                  context,
                ).pop<_Addition>((points: points, reason: reason))
              : null,
          child: const Text('أضف'),
        ),
      ],
    );
  }
}
