/// The tabs of the admin's head-to-head dashboard beyond the rounds
/// (batch 93): the month's groups with their tables, matches and late
/// seats; one player's month; the settings, the days kept from automatic
/// approval and a manual run of the jobs; and the month report with the
/// admin log. Every rule is the server's: these pages show what it decided
/// and send the admin's choice, nothing more.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/format/timestamps.dart';
import '../../../../core/providers.dart';
import '../../../h2h/h2h_texts.dart';
import '../../../h2h/widgets/h2h_share_cards.dart';
import '../../../h2h/widgets/h2h_standings_table.dart';
import '../../widgets/admin_ui_kit.dart';
import 'h2h_admin_section.dart';

part 'h2h_admin_tabs_controls.dart';
part 'h2h_admin_tabs_groups.dart';

/// `GET /admin/h2h/groups?day=`.
final adminH2hGroupsProvider = FutureProvider.autoDispose
    .family<H2hAdminGroupsDto, String?>((ref, day) async {
      return switch (await ref.watch(adminApiProvider).h2hGroups(day: day)) {
        Ok<H2hAdminGroupsDto>(:final value) => value,
        Err<H2hAdminGroupsDto>(:final error) => throw error,
      };
    });

/// `GET /admin/h2h/groups/{id}/rounds/{n}?day=`.
final adminH2hGroupRoundProvider = FutureProvider.autoDispose
    .family<H2hGroupRoundDto, ({String leagueId, int round, String? day})>((
      ref,
      key,
    ) async {
      return switch (await ref
          .watch(adminApiProvider)
          .h2hGroupRound(
            leagueId: key.leagueId,
            round: key.round,
            day: key.day,
          )) {
        Ok<H2hGroupRoundDto>(:final value) => value,
        Err<H2hGroupRoundDto>(:final error) => throw error,
      };
    });

/// `GET /admin/h2h/players/{id}`.
final adminH2hPlayerProvider = FutureProvider.autoDispose
    .family<MyH2hLeagueDto, String>((ref, userId) async {
      return switch (await ref.watch(adminApiProvider).h2hPlayer(userId)) {
        Ok<MyH2hLeagueDto>(:final value) => value,
        Err<MyH2hLeagueDto>(:final error) => throw error,
      };
    });

/// `GET /admin/h2h/controls?day=`.
final adminH2hControlsProvider = FutureProvider.autoDispose
    .family<H2hControlsDto, String?>((ref, day) async {
      return switch (await ref.watch(adminApiProvider).h2hControls(day: day)) {
        Ok<H2hControlsDto>(:final value) => value,
        Err<H2hControlsDto>(:final error) => throw error,
      };
    });

/// `GET /admin/h2h/report?day=`.
final adminH2hReportProvider = FutureProvider.autoDispose
    .family<H2hMonthReportDto, String?>((ref, day) async {
      return switch (await ref.watch(adminApiProvider).h2hReport(day: day)) {
        Ok<H2hMonthReportDto>(:final value) => value,
        Err<H2hMonthReportDto>(:final error) => throw error,
      };
    });

/// A line of the admin log, in words.
String h2hAdminActionLabel(String action) => switch (action) {
  'settings_saved' => 'حفظ الإعدادات',
  'day_excluded' => 'استبعاد يوم من الاعتماد التلقائي',
  'day_included' => 'إرجاع يوم إلى الاعتماد التلقائي',
  'round_approved' => 'اعتماد جولة',
  'round_withdrawn' => 'سحب جولة',
  'seat_added' => 'إضافة لاعب متأخر',
  'jobs_run' => 'تشغيل مهام الدوري',
  'pilot_started' => 'بدء الشهر التجريبي',
  'groups_added' => 'إضافة مجموعات',
  'seat_moved' => 'تبديل مقعد (هبوط وصعود)',
  'round_excused' => 'إعفاء جولة من حساب الغياب',
  'reserve_added' => 'إضافة احتياط',
  'reserve_removed' => 'حذف احتياط',
  'points_added' => 'إضافة نقاط دوري',
  _ => action,
};

/// What a line of the admin log was done to, in words; empty when the
/// line carries nothing this build knows how to say.
String h2hAdminActionDetail(Map<String, Object?> detail) {
  final List<String> parts = <String>[];
  final Object? day = detail['day'];
  if (day is String) parts.add(h2hDayLabel(day));
  final Object? round = detail['round'];
  if (round is int) parts.add('الجولة $round');
  final Object? slot = detail['slot'];
  if (slot is int) parts.add('المقعد ${slot + 1}');
  final Object? auto = detail['auto_approve'];
  if (auto is bool) {
    parts.add(auto ? 'الاعتماد التلقائي: يعمل' : 'الاعتماد التلقائي: متوقف');
  }
  final Object? lead = detail['lead_hours'];
  if (lead is int) parts.add('المهلة $lead ساعة');
  final Object? days = detail['min_active_days'];
  if (days is int) parts.add('أيام النشاط $days');
  final Object? approved = detail['approved'];
  if (approved is int) parts.add('اعتُمدت $approved');
  final Object? locked = detail['locked'];
  if (locked is int) parts.add('جُمّدت $locked');
  final Object? closed = detail['closed_months'];
  if (closed is int) parts.add('أُغلق $closed');
  final Object? seats = detail['drawn_seats'];
  if (seats is int) parts.add('مقاعد القرعة $seats');
  final Object? groups = detail['groups'];
  if (groups is int) parts.add('المجموعات $groups');
  final Object? added = detail['seats'];
  if (added is int) parts.add('المقاعد $added');
  return parts.join(' · ');
}

/// A month's outcome in words.
String h2hOutcomeLabel(String outcome) => switch (outcome) {
  'promoted' => 'صعود',
  'held' => 'بقاء',
  'relegated' => 'هبوط',
  'out' => 'خارج القرعة القادمة',
  _ => outcome,
};

/// A player's state in the month, in words.
String h2hAdminStateLabel(String state) => switch (state) {
  'not_started' => 'لم يبدأ الدوري لهذا اللاعب',
  'draw_pending' => 'بانتظار قرعة الشهر',
  'not_in_draw' => 'ليس في قرعة هذا الشهر',
  'open' => 'يلعب هذا الشهر',
  'waiting_list' => 'في مجموعة الغائبين بعد غيابه',
  _ => state,
};

List<Widget> _loading() => const <Widget>[
  Padding(
    padding: EdgeInsets.all(AppSpacing.xl),
    child: Center(child: CircularProgressIndicator()),
  ),
];

List<Widget> _failed(Object error, VoidCallback onRetry, String what) =>
    <Widget>[
      Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: <Widget>[
            Text(
              error is AppError ? h2hAdminErrorMessage(error) : what,
              key: const Key('admin.h2h.tab.error'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ],
        ),
      ),
    ];

TextStyle? _heading(BuildContext context) => context.text.titleSmall?.copyWith(
  color: context.tokens.textPrimary,
  fontWeight: FontWeight.w700,
);

TextStyle? _muted(BuildContext context) =>
    context.text.bodySmall?.copyWith(color: context.tokens.textSecondary);

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final bool? answer = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: <Widget>[
        TextButton(
          key: const Key('admin.h2h.confirm.cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const Key('admin.h2h.confirm.ok'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return answer ?? false;
}

// ---------------------------------------------------------------------------
// لاعب

/// One player's month, as they see it, found by name or email.
class H2hAdminPlayerTab extends ConsumerStatefulWidget {
  /// Creates the tab under [header].
  const H2hAdminPlayerTab({super.key, required this.header});

  /// The dashboard's header, drawn first in the list.
  final List<Widget> header;

  @override
  ConsumerState<H2hAdminPlayerTab> createState() => _H2hAdminPlayerTabState();
}

class _H2hAdminPlayerTabState extends ConsumerState<H2hAdminPlayerTab> {
  final TextEditingController _search = TextEditingController();
  List<UserSummaryDto> _found = const <UserSummaryDto>[];
  UserSummaryDto? _picked;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final String query = _search.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final Result<UserListDto> result = await ref
        .read(adminApiProvider)
        .listUsers(search: query, limit: 20);
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (result) {
        case Ok<UserListDto>(:final value):
          _found = value.users;
          _picked = null;
          if (value.users.isEmpty) _message = 'لا لاعب بهذا الاسم أو البريد';
        case Err<UserListDto>(:final error):
          _message = h2hAdminErrorMessage(error);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final UserSummaryDto? picked = _picked;
    return ListView(
      key: const Key('admin.h2h.player.list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: <Widget>[
        ...widget.header,
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('ابحث عن لاعب', style: _heading(context)),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'ترى شهره كما يراه هو: مجموعته وترتيبه وجولاته ونقاطه.',
                style: _muted(context),
              ),
              const SizedBox(height: AppSpacing.sm),
              AdminTextField(
                key: const Key('admin.h2h.player.search'),
                controller: _search,
                hint: 'الاسم أو البريد كاملاً',
                prefixIcon: Icons.search_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              AdminPrimaryButton(
                key: const Key('admin.h2h.player.find'),
                label: 'بحث',
                icon: Icons.search_rounded,
                loading: _busy,
                onPressed: _busy ? null : () => unawaited(_find()),
              ),
              if (_message != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _message!,
                  key: const Key('admin.h2h.player.message'),
                  style: _muted(context),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final UserSummaryDto u in _found)
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              key: Key('admin.h2h.player.user.${u.id}'),
              selected: picked?.id == u.id,
              title: Text(u.displayName.isEmpty ? h2hUnnamed : u.displayName),
              subtitle: u.email == null ? null : Text(u.email!),
              onTap: () => setState(() => _picked = u),
            ),
          ),
        if (picked != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          _PlayerMonth(user: picked),
        ],
      ],
    );
  }
}

/// The month of [user], as `GET /me/h2h-league` reads it for them.
class _PlayerMonth extends ConsumerWidget {
  const _PlayerMonth({required this.user});

  final UserSummaryDto user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<MyH2hLeagueDto> value = ref.watch(
      adminH2hPlayerProvider(user.id),
    );
    final List<Widget> children = value.when<List<Widget>>(
      loading: _loading,
      error: (Object error, _) => _failed(
        error,
        () => ref.invalidate(adminH2hPlayerProvider(user.id)),
        'تعذّر تحميل شهر اللاعب',
      ),
      data: (MyH2hLeagueDto month) => _month(context, month),
    );
    return AdminCard(
      key: Key('admin.h2h.player.month.${user.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  List<Widget> _month(BuildContext context, MyH2hLeagueDto month) {
    final String name = user.displayName.isEmpty
        ? h2hUnnamed
        : user.displayName;
    final bool open = month.state == 'open';
    return <Widget>[
      Text(
        '$name · ${h2hMonthLabel(month.monthStart)}',
        style: _heading(context),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        h2hAdminStateLabel(month.state),
        key: const Key('admin.h2h.player.state'),
        style: _muted(context),
      ),
      if (open) ...<Widget>[
        Text(
          '${h2hGroupTitle(month.monthStart, month.division ?? 4, month.groupIndex ?? 0)}'
          '${month.isPilot ? ' · شهر تجريبي' : ''}',
          style: _muted(context),
        ),
        Text(
          month.myRank > 0
              ? 'المركز ${h2hRankLabel(month.myRank, month.standings.length)}'
              : 'لا ترتيب قبل أول جولة مكتملة',
          style: _muted(context),
        ),
        Text(h2hDaysLeftLabel(month.daysLeft), style: _muted(context)),
        const SizedBox(height: AppSpacing.sm),
        if (month.rounds.isEmpty)
          Text('لا جولات معتمدة بعد', style: _muted(context)),
        for (final H2hRoundViewDto r in month.rounds)
          Padding(
            key: Key('admin.h2h.player.round.${r.round}'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(
              'الجولة ${r.round} · ${h2hDayLabel(r.day)} · '
              '${h2hRoundStatusLabel(r.status)} · '
              '${r.opponentHidden
                  ? h2hSecretOpponent
                  : r.opponentUserId == null
                  ? h2hEmptySeatName(r.day)
                  : ((r.opponentName ?? '').isEmpty ? h2hUnnamed : r.opponentName!)}'
              '${r.myPoints == null ? '' : ' · ${r.myPoints} - ${r.opponentPoints == null ? '-' : h2hPointsLabel(r.opponentPoints!)}'}'
              '${r.result == null ? '' : ' · ${h2hResultLabel(r.result!)}'}'
              '${r.secretToPlayers ? ' · $h2hOwnerOnlyTag' : ''}',
              style: context.text.bodyMedium?.copyWith(
                color: context.tokens.textPrimary,
              ),
            ),
          ),
      ],
    ];
  }
}

// ---------------------------------------------------------------------------
// التقرير والسجل

/// How the month went, and the latest lines of the admin log.
class H2hAdminReportTab extends ConsumerWidget {
  /// Creates the tab for the month containing [day] (the server's month
  /// when null), under [header].
  const H2hAdminReportTab({super.key, required this.day, required this.header});

  /// A day of the month shown, or null for the current one.
  final String? day;

  /// The dashboard's header, drawn first in the list.
  final List<Widget> header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<H2hMonthReportDto> report = ref.watch(
      adminH2hReportProvider(day),
    );
    final AsyncValue<H2hControlsDto> controls = ref.watch(
      adminH2hControlsProvider(day),
    );
    return ListView(
      key: const Key('admin.h2h.report.list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: <Widget>[
        ...header,
        ...report.when<List<Widget>>(
          loading: _loading,
          error: (Object error, _) => _failed(
            error,
            () => ref.invalidate(adminH2hReportProvider(day)),
            'تعذّر تحميل التقرير',
          ),
          data: (H2hMonthReportDto r) => <Widget>[_reportCard(context, r)],
        ),
        const SizedBox(height: AppSpacing.md),
        Text('سجل الإجراءات', style: _heading(context)),
        const SizedBox(height: AppSpacing.sm),
        ...controls.when<List<Widget>>(
          loading: _loading,
          error: (Object error, _) => _failed(
            error,
            () => ref.invalidate(adminH2hControlsProvider(day)),
            'تعذّر تحميل السجل',
          ),
          data: (H2hControlsDto data) => <Widget>[
            if (data.actions.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  'لا إجراءات مسجّلة بعد',
                  key: Key('admin.h2h.log.empty'),
                  textAlign: TextAlign.center,
                ),
              ),
            for (final H2hAdminActionDto a in data.actions)
              AdminCard(
                key: Key('admin.h2h.log.${a.id}'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      h2hAdminActionLabel(a.action),
                      style: context.text.bodyMedium?.copyWith(
                        color: context.tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (h2hAdminActionDetail(a.detail).isNotEmpty)
                      Text(
                        h2hAdminActionDetail(a.detail),
                        style: _muted(context),
                      ),
                    Text(
                      '${a.actorId == null ? 'النظام' : ((a.actorName ?? '').isEmpty ? 'مشرف' : a.actorName!)} · '
                      '${formatTimestamp(context, a.actedAt)}',
                      style: _muted(context),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _reportCard(BuildContext context, H2hMonthReportDto r) {
    final List<String> divisions = <String>[
      for (final MapEntry<String, int> e in r.groupsByDivision.entries)
        h2hDivisionTally(r.monthStart, int.tryParse(e.key) ?? 4, e.value),
    ];
    final List<String> outcomes = <String>[
      for (final MapEntry<String, int> e in r.outcomes.entries)
        '${h2hOutcomeLabel(e.key)}: ${e.value}',
    ];
    return AdminCard(
      key: const Key('admin.h2h.report'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'تقرير ${h2hMonthLabel(r.monthStart)}'
            '${r.isPilot ? ' (تجريبي)' : ''}',
            style: _heading(context),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            r.drawn
                ? 'القرعة: ${r.drawnAt == null ? 'أُجريت' : formatTimestamp(context, r.drawnAt!)}'
                : 'القرعة: لم تُجرَ بعد',
            key: const Key('admin.h2h.report.draw'),
            style: _muted(context),
          ),
          if (r.drawn) ...<Widget>[
            Text(
              'مقاعد القرعة: ${r.drawnSeats} · المقاعد الآن: ${r.seats}',
              key: const Key('admin.h2h.report.seats'),
              style: _muted(context),
            ),
            if (divisions.isNotEmpty)
              Text(
                '${h2hUsesEliteDraw(r.monthStart) ? '' : 'المجموعات: '}'
                '${divisions.join(' · ')}',
                style: _muted(context),
              ),
          ],
          Text(
            r.closed
                ? 'الإغلاق: ${r.closedAt == null ? 'تم' : formatTimestamp(context, r.closedAt!)}'
                      ' · حُكم على ${r.closedMembers} لاعباً'
                : 'الإغلاق: لم يُغلق الشهر بعد',
            key: const Key('admin.h2h.report.closed'),
            style: _muted(context),
          ),
          if (outcomes.isNotEmpty)
            Text(outcomes.join(' · '), style: _muted(context)),
        ],
      ),
    );
  }
}
