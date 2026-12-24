library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// NKadm06bb_01

import '../../../../core/design/app_typography.dart';
import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/format/timestamps.dart';
import '../../../../core/time/riyadh_day_turnover.dart';
import '../../../../core/ui/accessible_date_picker.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../admin_providers.dart';
import '../../widgets/admin_confirm_sheet.dart';
import '../../widgets/admin_message_sheet.dart';
import '../../widgets/admin_rename_sheet.dart';
import '../../widgets/admin_ui_kit.dart';
// NKadm06ba_01
import 'ledger_lookup_section.dart';

// NKadm06a_05
/// One player's page, picked in the players page's search: his name, his
/// suspension and his predictions.
class UserSanctionSection extends ConsumerStatefulWidget {
  const UserSanctionSection({super.key, required this.user});

  final UserSummaryDto user;

  @override
  ConsumerState<UserSanctionSection> createState() =>
      _UserSanctionSectionState();
}

class _UserSanctionSectionState extends ConsumerState<UserSanctionSection> {
  // NKadm06bb_02
  UserSummaryDto? _selectedUser;
  AdminUserPredictionFilter _filter = AdminUserPredictionFilter.today;
  DateTime? _selectedDate;

  // NKadm06a_06
  @override
  void initState() {
    super.initState();
    _selectedUser = widget.user;
  }

  // NKadm06a_07
  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showAccessibleDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2026),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _filter = AdminUserPredictionFilter.date;
      _selectedDate = picked;
    });
  }

  ({DateTime? fromUtc, DateTime? toUtc}) _range() {
    final now = DateTime.now();
    late final DateTime start;
    late final DateTime end;
    switch (_filter) {
      // Riyadh days, the days the players' matches are filed under.
      case AdminUserPredictionFilter.today:
        start = RiyadhDayTurnover.opensAt(RiyadhDayTurnover.dayKeyOf(now));
        end = start.add(const Duration(days: 1));
      case AdminUserPredictionFilter.yesterday:
        end = RiyadhDayTurnover.opensAt(RiyadhDayTurnover.dayKeyOf(now));
        start = end.subtract(const Duration(days: 1));
      case AdminUserPredictionFilter.date:
        final selected = _selectedDate ?? now;
        start = RiyadhDayTurnover.opensAt(selected);
        end = start.add(const Duration(days: 1));
      case AdminUserPredictionFilter.all:
        return (fromUtc: null, toUtc: null);
    }
    return (fromUtc: start.toUtc(), toUtc: end.toUtc());
  }

  @override
  Widget build(BuildContext context) {
    // NKadm06a_08
    // A suspend or reinstate shows on the picked account at once.
    ref.listen<AsyncValue<UserSanctionResultDto>?>(
      userSanctionControllerProvider,
      (previous, next) {
        final UserSummaryDto? current = _selectedUser;
        if (next is AsyncData<UserSanctionResultDto> &&
            current != null &&
            current.id == next.value.userId) {
          setState(
            () => _selectedUser = UserSummaryDto(
              id: current.id,
              email: current.email,
              displayName: current.displayName,
              status: next.value.status,
            ),
          );
        }
      },
    );
    final AsyncValue<UserSanctionResultDto>? sanctionState = ref.watch(
      userSanctionControllerProvider,
    );
    // NKadm06bb_03
    final user = _selectedUser;
    final range = _range();
    final query = user == null
        ? null
        : AdminUserPredictionQuery(
            userId: user.id,
            fromUtc: range.fromUtc,
            toUtc: range.toUtc,
          );

    return ListView(
      // NKadm06bb_04
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        // NKadm06a_09
        if (user != null && query != null) ...[
          // NKadm06bb_05
          _ProfileHeader(user: user, name: _nameOf(user)),
          const SizedBox(height: AppSpacing.md),
          _actions(user),
          const SizedBox(height: AppSpacing.lg),
          ..._sanction(user, sanctionState),
          const SizedBox(height: AppSpacing.lg),
          _PredictionFilters(
            filter: _filter,
            selectedDate: _selectedDate,
            onFilterChanged: (filter) => setState(() => _filter = filter),
            onPickDate: _pickDate,
          ),
          const SizedBox(height: AppSpacing.md),
          _PredictionHistoryTable(query: query),
        ],
      ],
    );
  }

  // NKadm06bb_06
  Widget _actions(UserSummaryDto user) => AdminCard(
    key: const Key('admin.users.manageCard'),
    padding: EdgeInsets.zero,
    child: Column(
      children: <Widget>[
        AdminSectionRow(
          key: const Key('admin.users.ledgerRow'),
          title: 'سجل نقاطه',
          icon: Icons.receipt_long_rounded,
          status: 'حركة نقاطه في شهر',
          onTap: () => unawaited(_openPoints(user)),
        ),
        AdminSectionRow(
          key: const Key('admin.users.messageRow'),
          title: 'مراسلته',
          icon: Icons.forum_rounded,
          status: 'رسالة في محادثة الدعم مع إشعار',
          onTap: () => unawaited(_message(user)),
        ),
        AdminSectionRow(
          key: const Key('admin.users.renameRow'),
          title: 'تعديل اسمه',
          icon: Icons.badge_rounded,
          status: 'بسبب يُكتب في سجل التدقيق',
          onTap: () => unawaited(_rename(user)),
        ),
      ],
    ),
  );

  // NKadm06bb_07
  /// The suspension, apart from the rows: its button, and what came of it.
  List<Widget> _sanction(
    UserSummaryDto user,
    AsyncValue<UserSanctionResultDto>? state,
  ) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final bool suspended = user.status == 'suspended';
    final bool busy = state is AsyncLoading<UserSanctionResultDto>;
    return <Widget>[
      AppButton(
        key: Key(suspended ? 'admin.users.reinstate' : 'admin.users.suspend'),
        label: suspended ? l10n.adminReinstateButton : l10n.adminSuspendButton,
        variant: suspended ? AppButtonVariant.primary : AppButtonVariant.danger,
        size: AppButtonSize.medium,
        loading: busy,
        onPressed: busy
            ? null
            : () => unawaited(_act(user, suspend: !suspended)),
      ),
      if (state is AsyncError<UserSanctionResultDto>)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            ErrorPresenter.messageOf(state.error),
            key: const Key('admin.users.error'),
            style: TextStyle(color: tokens.errorText),
          ),
        ),
      if (state is AsyncData<UserSanctionResultDto> &&
          state.value.userId == user.id)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(
            state.value.status == 'suspended'
                ? 'تم تعليق «${_nameOf(user)}» وإخفاؤه من اللوحات'
                : 'أُعيد تفعيل «${_nameOf(user)}» وعاد إلى اللوحات',
            key: const Key('admin.users.result'),
          ),
        ),
    ];
  }

  /// His points log over his page; back returns here.
  Future<void> _openPoints(UserSummaryDto user) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => Scaffold(
            key: const Key('admin.users.pointsPage'),
            backgroundColor: context.tokens.background,
            appBar: AppBar(title: const Text('نقاط اللاعب')),
            body: SafeArea(child: LedgerLookupSection(player: user)),
          ),
        ),
      );

  Future<void> _message(UserSummaryDto user) async {
    final bool? sent = await showAdminMessageSheet(
      context,
      playerId: user.id,
      playerName: _nameOf(user),
    );
    if (sent != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('أُرسلت الرسالة إلى «${_nameOf(user)}» في محادثة الدعم'),
      ),
    );
  }

  static String _nameOf(UserSummaryDto user) =>
      user.displayName.isEmpty ? (user.email ?? user.id) : user.displayName;

  // NKadm06bb_08
  /// The sheet sends the rename and keeps a refusal in itself.
  Future<void> _rename(UserSummaryDto user) async {
    final UserSummaryDto? renamed = await showAdminRenameSheet(
      context,
      userId: user.id,
      currentName: user.displayName,
    );
    if (renamed == null || !mounted) return;
    setState(() => _selectedUser = renamed);
    ref.invalidate(auditLogProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم تعديل الاسم إلى «${renamed.displayName}»')),
    );
  }

  /// A suspension hides a player and his points from every board, so both
  /// ways ask by his name (audit L-11) with the reason the server keeps.
  Future<void> _act(UserSummaryDto user, {required bool suspend}) async {
    final String name = _nameOf(user);
    final String? reason = await showAdminConfirmSheet(
      context,
      title: suspend ? 'تعليق «$name»؟' : 'إعادة تفعيل «$name»؟',
      impact: suspend
          ? 'يختفي هو ونقاطه من كل اللوحات حتى إعادة تفعيله.'
          : 'يعود هو ونقاطه إلى اللوحات.',
      confirmLabel: suspend ? 'علّقه' : 'أعد تفعيله',
      askReason: true,
      destructive: suspend,
    );
    if (reason == null || !mounted) return;
    final notifier = ref.read(userSanctionControllerProvider.notifier);
    if (suspend) {
      await notifier.suspend(user.id, reason);
    } else {
      await notifier.reinstate(user.id, reason);
    }
  }
}

enum AdminUserPredictionFilter { today, yesterday, all, date }

// NKadm06a_11
/// Finds a player by name. When the page [onSelected] opened is left, the
/// list is read again: the account may have changed there.
class UserSearchCard extends ConsumerStatefulWidget {
  const UserSearchCard({
    super.key,
    required this.onSelected,
    this.initialQuery,
  });

  // NKadm07b_08
  /// A name to look for as soon as the card is shown.
  final String? initialQuery;

  final Future<void> Function(UserSummaryDto user) onSelected;

  @override
  ConsumerState<UserSearchCard> createState() => _UserSearchCardState();
}

class _UserSearchCardState extends ConsumerState<UserSearchCard> {
  final TextEditingController _searchController = TextEditingController();

  // NKadm07b_09
  @override
  void initState() {
    super.initState();
    final String query = widget.initialQuery?.trim() ?? '';
    if (query.isEmpty) return;
    _searchController.text = query;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _search();
    });
  }

  void _search() {
    ref
        .read(usersLookupControllerProvider.notifier)
        .search(_searchController.text.trim());
  }

  // NKadm06a_12
  Future<void> _pick(UserSummaryDto user) async {
    await widget.onSelected(user);
    if (mounted) _search();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(usersLookupControllerProvider);
    final tokens = context.tokens;
    final searching = search is AsyncLoading<UserListDto>;
    return AdminCard(
      key: const Key('admin.users.predictionSearch.card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: AdminTextField(
                  key: const Key('admin.users.predictionSearch.field'),
                  controller: _searchController,
                  hint: 'ابحث باسم المستخدم',
                  prefixIcon: Icons.search_rounded,
                  enabled: !searching,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              SizedBox(
                width: 120,
                child: AppButton(
                  key: const Key('admin.users.predictionSearch.button'),
                  label: 'بحث',
                  onPressed: searching ? null : _search,
                  loading: searching,
                ),
              ),
            ],
          ),
          if (search != null) ...[
            const SizedBox(height: AppSpacing.md),
            search.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.md),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (error, _) => Text(
                ErrorPresenter.messageOf(error),
                style: TextStyle(color: tokens.errorText),
              ),
              data: (dto) => dto.users.isEmpty
                  ? const Text('لا يوجد مستخدمون مطابقون.')
                  : Column(
                      children: [
                        for (final user in dto.users)
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.sm,
                            ),
                            // A ListTile paints its color and ink on the
                            // nearest Material; the card would hide them.
                            child: Material(
                              type: MaterialType.transparency,
                              child: ListTile(
                                key: Key(
                                  'admin.users.predictionSearch.result.${user.id}',
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: tokens.border),
                                ),
                                // NKadm06a_13
                                tileColor: tokens.surfaceElevated,
                                leading: CircleAvatar(
                                  backgroundColor: tokens.primary,
                                  child: Text(
                                    user.displayName.isEmpty
                                        ? '؟'
                                        : user.displayName.substring(0, 1),
                                    style: TextStyle(color: tokens.onPrimary),
                                  ),
                                ),
                                title: Text(
                                  user.displayName.isEmpty
                                      ? user.email ?? user.id
                                      : user.displayName,
                                ),
                                subtitle: Text(
                                  user.email ?? user.id,
                                  style: TextStyle(color: tokens.textSecondary),
                                ),
                                trailing: Text(
                                  user.status == 'suspended' ? 'معلَّق' : 'نشط',
                                  style: TextStyle(color: tokens.textSecondary),
                                ),
                                onTap: () => unawaited(_pick(user)),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

// NKadm06bb_09
/// Who he is and how he stands, in a pill and in words.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.user, required this.name});

  final UserSummaryDto user;
  final String name;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool suspended = user.status == 'suspended';
    final String? email = user.email;
    return AdminCard(
      key: const Key('admin.users.predictionSearch.summary'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CircleAvatar(
            radius: 28,
            backgroundColor: tokens.primary,
            child: Text(
              user.displayName.isEmpty ? '؟' : user.displayName.substring(0, 1),
              style: TextStyle(
                color: tokens.onPrimary,
                fontSize: AppFontSize.s24,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name,
                  key: const Key('admin.users.selectedName'),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (email != null && email != name)
                  Text(
                    email,
                    textDirection: TextDirection.ltr,
                    style: context.text.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                AppBadge(
                  label: suspended ? 'معلَّق' : 'نشط',
                  tone: suspended ? AppBadgeTone.danger : AppBadgeTone.success,
                  icon: Icons.circle,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  suspended
                      ? 'مخفي هو ونقاطه من كل اللوحات'
                      : 'ظاهر في اللوحات',
                  key: const Key('admin.users.selectedStatus'),
                  style: context.text.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PredictionFilters extends StatelessWidget {
  const _PredictionFilters({
    required this.filter,
    required this.selectedDate,
    required this.onFilterChanged,
    required this.onPickDate,
  });

  final AdminUserPredictionFilter filter;
  final DateTime? selectedDate;
  final ValueChanged<AdminUserPredictionFilter> onFilterChanged;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          _FilterButton(
            label: 'اليوم',
            selected: filter == AdminUserPredictionFilter.today,
            onPressed: () => onFilterChanged(AdminUserPredictionFilter.today),
          ),
          _FilterButton(
            label: 'أمس',
            selected: filter == AdminUserPredictionFilter.yesterday,
            onPressed: () =>
                onFilterChanged(AdminUserPredictionFilter.yesterday),
          ),
          _FilterButton(
            label: 'كل التوقعات',
            selected: filter == AdminUserPredictionFilter.all,
            onPressed: () => onFilterChanged(AdminUserPredictionFilter.all),
          ),
          _FilterButton(
            label: selectedDate == null
                ? 'اختيار تاريخ'
                : '${selectedDate!.year}-${selectedDate!.month.toString().padLeft(2, '0')}-${selectedDate!.day.toString().padLeft(2, '0')}',
            selected: filter == AdminUserPredictionFilter.date,
            onPressed: onPickDate,
          ),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return selected
        ? FilledButton(onPressed: onPressed, child: Text(label))
        : OutlinedButton(onPressed: onPressed, child: Text(label));
  }
}

class _PredictionHistoryTable extends ConsumerWidget {
  const _PredictionHistoryTable({required this.query});

  final AdminUserPredictionQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminUserPredictionHistoryProvider(query));
    return state.when(
      loading: () => const AdminCard(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xl),
            child: CircularProgressIndicator(),
          ),
        ),
      ),
      error: (error, _) => AdminCard(
        child: AdminErrorBanner(
          key: const Key('admin.users.predictionSearch.error'),
          message: ErrorPresenter.messageOf(error),
        ),
      ),
      data: (history) => _HistoryData(history: history),
    );
  }
}

class _HistoryData extends StatelessWidget {
  const _HistoryData({required this.history});

  final AdminUserPredictionHistoryDto history;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: <Widget>[
            _StatCard(
              label: 'عدد التوقعات',
              value: '${history.predictionCount}',
              icon: Icons.rule_folder_rounded,
              color: tokens.primary,
            ),
            _StatCard(
              label: 'نتيجة دقيقة',
              value: '${history.exactCount}',
              icon: Icons.check_circle_rounded,
              color: tokens.success,
            ),
            _StatCard(
              label: 'دبل صحيح',
              value: '${history.correctDoubleCount}',
              icon: Icons.local_fire_department_rounded,
              color: tokens.goldAccent,
            ),
            _StatCard(
              label: 'مجموع النقاط',
              value: '${history.totalPoints}',
              icon: Icons.emoji_events_rounded,
              color: tokens.primary,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // Script 261: the matches not yet started are sealed, for the
        // admins too; only their number comes.
        if (history.sealedCount > 0) ...<Widget>[
          AdminCard(
            child: Row(
              children: <Widget>[
                Icon(Icons.lock_clock_rounded, color: tokens.textSecondary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${history.sealedCount} من توقعاته لمباريات لم تبدأ: '
                    'مخفية حتى انطلاقها، كما عن كل اللاعبين. يطّلع عليها '
                    'الدعم من محادثته فقط، ويُبلَّغ بذلك.',
                    key: const Key('admin.users.predictionSearch.sealed'),
                    style: context.text.bodyMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (history.predictions.isEmpty)
          const AdminCard(
            child: AdminEmptyState(
              icon: Icons.rule_folder_outlined,
              title: 'لا توجد توقعات ضمن الفلتر المحدد.',
            ),
          )
        else
          AdminCard(
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const <DataColumn>[
                  DataColumn(label: Text('#')),
                  DataColumn(label: Text('وقت المباراة')),
                  DataColumn(label: Text('الدوري')),
                  DataColumn(label: Text('المباراة')),
                  DataColumn(label: Text('توقع المستخدم')),
                  DataColumn(label: Text('النتيجة النهائية')),
                  DataColumn(label: Text('الحالة')),
                  DataColumn(label: Text('الدبل')),
                  DataColumn(label: Text('النقاط')),
                ],
                rows: [
                  for (var i = 0; i < history.predictions.length; i++)
                    _predictionRow(context, history.predictions[i], i + 1),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static DataRow _predictionRow(
    BuildContext context,
    AdminUserPredictionRowDto prediction,
    int index,
  ) {
    final tokens = context.tokens;
    final status = _statusFor(prediction);
    return DataRow(
      cells: <DataCell>[
        DataCell(Text('$index')),
        DataCell(Text(formatTimestamp(context, prediction.kickoffAt))),
        DataCell(Text(prediction.leagueName ?? '—')),
        DataCell(
          Text(
            '${prediction.homeTeam} × ${prediction.awayTeam}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DataCell(
          Text(
            '${prediction.predictedHomeGoals} - ${prediction.predictedAwayGoals}',
            textDirection: TextDirection.ltr,
          ),
        ),
        DataCell(
          Text(
            prediction.finalHomeGoals == null ||
                    prediction.finalAwayGoals == null
                ? '—'
                : '${prediction.finalHomeGoals} - ${prediction.finalAwayGoals}',
            textDirection: TextDirection.ltr,
          ),
        ),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(status.icon, size: 18, color: status.color(tokens)),
              const SizedBox(width: AppSpacing.xs),
              Text(status.label),
            ],
          ),
        ),
        DataCell(Text(prediction.isDouble ? '🔥' : '—')),
        DataCell(Text(prediction.points?.toString() ?? '—')),
      ],
    );
  }

  static _StatusInfo _statusFor(AdminUserPredictionRowDto prediction) {
    return switch (prediction.grade) {
      'exact_scoreline' =>
        prediction.isDouble
            ? const _StatusInfo(
                '🔥 دبل صحيح',
                Icons.local_fire_department_rounded,
                _gold,
              )
            : const _StatusInfo(
                '✅ نتيجة دقيقة',
                Icons.check_circle_rounded,
                _success,
              ),
      'correct_outcome' => const _StatusInfo(
        '✅ نتيجة صحيحة',
        Icons.check_circle_outline_rounded,
        _success,
      ),
      'incorrect' => const _StatusInfo(
        '❌ توقع خاطئ',
        Icons.cancel_rounded,
        _error,
      ),
      'pending' => const _StatusInfo(
        '⏳ بانتظار النتيجة',
        Icons.schedule_rounded,
        _secondary,
      ),
      'missed' => const _StatusInfo(
        '— لم يتوقع',
        Icons.remove_circle_outline_rounded,
        _secondary,
      ),
      _ => const _StatusInfo('—', Icons.help_outline_rounded, _secondary),
    };
  }

  static Color _gold(AppTokens t) => t.gold;
  static Color _success(AppTokens t) => t.success;
  static Color _error(AppTokens t) => t.error;
  static Color _secondary(AppTokens t) => t.textSecondary;
}

class _StatusInfo {
  const _StatusInfo(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color Function(AppTokens) color;
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      child: AdminCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: <Widget>[
            Icon(icon, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    value,
                    style: context.text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
