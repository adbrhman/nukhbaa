library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/app_breakpoints.dart';
import '../../../../core/design/app_radius.dart';
import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/format/timestamps.dart';
import '../../../../core/time/riyadh_day_turnover.dart';
import '../../../../core/ui/forward_chevron.dart';
import '../../../auth/session_controller.dart';
import '../../../fixture_prediction/widgets/live_matches_chip.dart';
import '../../admin_providers.dart';
import '../../admin_sections.dart';
import '../../admin_support_providers.dart';
import '../../audit_action_labels.dart';
import '../../widgets/admin_month_card.dart';
import '../../widgets/admin_result_sheet.dart';
import '../../widgets/admin_ui_kit.dart';
import 'hidden_accounts_section.dart' show isOwnerAdminSession;
import 'owner_switches_section.dart'
    show
        ownerAppModeName,
        ownerAppModeProvider,
        ownerSwitchName,
        ownerSwitchesProvider;

// NKadm04a_01
/// Whether the signed-in admin holds an owner seat: the emergency bar and
/// the error row are the owner's, and nobody else's app asks for them.
final adminOwnerSeatProvider = Provider<bool>(
  (ref) => isOwnerAdminSession(ref.watch(sessionControllerProvider).value),
);

/// The switches whose being off is an emergency: saving predictions and the
/// two crownings.
const Set<String> _basicSwitches = <String>{
  'predictions',
  'crowning',
  'week_crowning',
};

/// What is not as usual right now, a line each; empty when all is. A read
/// that is null adds nothing: «يحتاج تدخلك» says what could not be checked.
List<String> adminEmergencyLines(AppModeDto? mode, OwnerSwitchesDto? switches) {
  final List<String> off = <String>[
    for (final OwnerSwitchDto line
        in switches?.switches ?? const <OwnerSwitchDto>[])
      if (!line.isOn && _basicSwitches.contains(line.key))
        ownerSwitchName(line.key),
  ];
  return <String>[
    if (mode != null && mode.mode != AppModeDto.normal)
      'وضع التطبيق: ${ownerAppModeName(mode.mode)}',
    if (off.isNotEmpty) 'موقوف: ${off.join('، ')}',
  ];
}

/// What [source] read; null while it is on its way or when it failed.
T? _readOf<T>(AsyncValue<T>? source) =>
    source == null || source.hasError ? null : source.value;

/// الرئيسية (2026-10-07): ما يحتاج قراراً الآن، ثم مباريات اليوم، ثم نبض
/// اللعبة، ثم آخر الإجراءات بجمل مقروءة.
///
/// كل رقم من API حقيقي. عدد اللاعبين من `GET /admin/user-stats` (تجميع
/// `COUNT(*)` على كل `identity.users`، لا صفحة `GET /admin/users`
/// المحدودة)، ولاعبو الأسبوع من `GET /admin/retention`، والأخطاء الجديدة
/// من [adminAttentionProvider]. كل مصدر يفشل وحده: يظهر
/// «تعذّر التحقق» مكانه بدل صفر غير صحيح، وتعمل بقية الصفحة.
///
/// «اليوم» هو يوم الرياض، يوم التطبيق في كل مكان (الهجرة 0076).
class AdminHomeSection extends ConsumerWidget {
  const AdminHomeSection({super.key, required this.onNavigate, this.now});

  final ValueChanged<AdminSection> onNavigate;

  /// The clock; null reads the real time. Tests pass a fixed one.
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminDashboardProvider);

    return RefreshIndicator(
      onRefresh: () {
        ref.invalidate(adminAttentionProvider);
        ref.invalidate(adminMonthPulseProvider);
        ref.invalidate(adminRetentionProvider);
        // NKadm04a_02
        ref.invalidate(adminSupportWaitingProvider);
        ref.invalidate(ownerAppModeProvider);
        ref.invalidate(ownerSwitchesProvider);
        return ref.refresh(adminDashboardProvider.future);
      },
      child: state.when(
        loading: () => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 320,
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        ),
        error: (error, _) => ListView(
          padding: const EdgeInsets.only(top: AppSpacing.xl),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            AdminErrorBanner(
              message: ErrorPresenter.messageOf(error),
              detail: 'تعذر تحميل أحد مصادر لوحة التحكم',
            ),
          ],
        ),
        data: (snapshot) => _HomeContent(
          snapshot: snapshot,
          now: (now ?? DateTime.now)(),
          onNavigate: onNavigate,
        ),
      ),
    );
  }
}

DateTime? _kickoff(CurrentMonthFixtureItemDto item) {
  final String? raw = item.fixture.kickoffAt;
  return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
}

bool _hasResult(CurrentMonthFixtureItemDto item) =>
    item.resultHomeGoals != null && item.resultAwayGoals != null;

/// Whether [item] is over at [now]: reported finished by the live feed, or
/// past [liveWindow] -- the same estimate the players' cards use.
bool _isOver(CurrentMonthFixtureItemDto item, DateTime now) {
  if (item.liveFinished ?? false) return true;
  final DateTime? kickoff = _kickoff(item);
  if (kickoff == null) return false;
  return now.toUtc().difference(kickoff) >= liveWindow;
}

/// The month's fixtures that are over at [now] with no result recorded.
/// A test fixture is left out: it is never scored by design (migration
/// 0098), so it would wait forever. Hidden ones never reach this feed.
List<CurrentMonthFixtureItemDto> fixturesAwaitingResult(
  List<CurrentMonthFixtureItemDto> items,
  DateTime now,
) {
  return <CurrentMonthFixtureItemDto>[
    for (final CurrentMonthFixtureItemDto item in items)
      if (!item.fixture.isTest && _isOver(item, now) && !_hasResult(item)) item,
  ];
}

/// The fixtures kicking off on [now]'s Riyadh day, earliest first.
List<CurrentMonthFixtureItemDto> riyadhTodayFixtures(
  List<CurrentMonthFixtureItemDto> items,
  DateTime now,
) {
  final DateTime today = RiyadhDayTurnover.riyadhDayOf(now);
  final List<(DateTime, CurrentMonthFixtureItemDto)> keyed =
      <(DateTime, CurrentMonthFixtureItemDto)>[];
  for (final CurrentMonthFixtureItemDto item in items) {
    final DateTime? kickoff = _kickoff(item);
    // Real matches only: a test fixture is the admins' own.
    if (kickoff != null &&
        !item.fixture.isTest &&
        RiyadhDayTurnover.riyadhDayOf(kickoff) == today) {
      keyed.add((kickoff, item));
    }
  }
  keyed.sort((a, b) => a.$1.compareTo(b.$1));
  return <CurrentMonthFixtureItemDto>[for (final k in keyed) k.$2];
}

// NKadm04b_02
/// The [limit] of [today] an admin should see first (adm04b): in play, then
/// over and awaiting a result, then still to come; a match with its result
/// only when there is room. Kickoff order within each.
List<CurrentMonthFixtureItemDto> firstForAdmin(
  List<CurrentMonthFixtureItemDto> today,
  DateTime now, {
  int limit = 3,
}) {
  int rank(CurrentMonthFixtureItemDto item) {
    if (_hasResult(item)) return 3;
    final DateTime? kickoff = _kickoff(item);
    if (kickoff == null || now.toUtc().isBefore(kickoff)) return 2;
    // NKadm04b_03
    return _isOver(item, now) ? 1 : 0;
  }

  final List<(int, int, CurrentMonthFixtureItemDto)> keyed =
      <(int, int, CurrentMonthFixtureItemDto)>[
        for (int i = 0; i < today.length; i++) (rank(today[i]), i, today[i]),
      ];
  keyed.sort(
    (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
  );
  return <CurrentMonthFixtureItemDto>[for (final k in keyed.take(limit)) k.$3];
}

/// Where [item] stands at [now], in words.
String fixturePhaseLabel(CurrentMonthFixtureItemDto item, DateTime now) {
  if (_hasResult(item)) {
    return 'انتهت ${item.resultHomeGoals}-${item.resultAwayGoals}';
  }
  final DateTime? kickoff = _kickoff(item);
  if (kickoff == null) return 'موعد غير محدد';
  if (now.toUtc().isBefore(kickoff)) return 'قادمة';
  if (_isOver(item, now)) return 'بانتظار النتيجة';
  return 'مباشرة';
}

/// One audit entry as a sentence: the action in words, the match's name
/// when the entry points at one of [fixtureNames], and the reason when one
/// was given. Ids never show.
String auditSentence(AuditEntryDto entry, Map<String, String> fixtureNames) {
  final StringBuffer out = StringBuffer(auditActionLabel(entry.action));
  final String? fixture = fixtureNames[entry.targetRef];
  if (fixture != null) out.write(': $fixture');
  final String? reason = entry.reason;
  if (reason != null && reason.isNotEmpty) out.write(' ($reason)');
  return out.toString();
}

String _teams(CurrentMonthFixtureItemDto item) =>
    '${item.fixture.homeTeam ?? 'غير محدد'} × '
    '${item.fixture.awayTeam ?? 'غير محدد'}';

class _HomeContent extends ConsumerWidget {
  const _HomeContent({
    required this.snapshot,
    required this.now,
    required this.onNavigate,
  });

  final AdminDashboardSnapshot snapshot;
  final DateTime now;
  final ValueChanged<AdminSection> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<CurrentMonthFixtureItemDto> fixtures =
        snapshot.currentMonthFixtures;
    // NKadm04a_03
    final bool owner = ref.watch(adminOwnerSeatProvider);
    final AsyncValue<AppModeDto>? mode = owner
        ? ref.watch(ownerAppModeProvider)
        : null;
    final AsyncValue<OwnerSwitchesDto>? switches = owner
        ? ref.watch(ownerSwitchesProvider)
        : null;
    final List<String> emergency = adminEmergencyLines(
      _readOf(mode),
      _readOf(switches),
    );
    return ListView(
      key: const Key('admin.dashboard.scroll'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: [
        // NKadm04a_04
        if (emergency.isNotEmpty) ...<Widget>[
          _EmergencyBar(
            lines: emergency,
            onTap: () => onNavigate(AdminSection.owner),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        _NeedsAttention(
          awaitingResult: fixturesAwaitingResult(fixtures, now).length,
          attention: owner ? ref.watch(adminAttentionProvider) : null,
          support: ref.watch(adminSupportWaitingProvider),
          month: ref.watch(adminMonthPulseProvider),
          mode: mode,
          switches: switches,
          onNavigate: onNavigate,
        ),
        // script 124: one tap to the daily jobs.
        const SizedBox(height: AppSpacing.md),
        _QuickActions(onNavigate: onNavigate),
        const SizedBox(height: AppSpacing.lg),
        _TodayFixtures(
          fixtures: firstForAdmin(riyadhTodayFixtures(fixtures, now), now),
          now: now,
          onOpenAll: () => onNavigate(AdminSection.fixtures),
        ),
        // script 124: the pulse before the month's board.
        const SizedBox(height: AppSpacing.lg),
        _Pulse(
          snapshot: snapshot,
          retention: ref.watch(adminRetentionProvider),
          now: now,
          onNavigate: onNavigate,
        ),
        const SizedBox(height: AppSpacing.lg),
        AdminMonthCard(
          pulse: ref.watch(adminMonthPulseProvider),
          now: now,
          onOpen: () => onNavigate(AdminSection.champions),
        ),
        const SizedBox(height: AppSpacing.lg),
        _RecentActivity(
          entries: snapshot.auditLog.entries,
          fixtureNames: <String, String>{
            for (final CurrentMonthFixtureItemDto item in fixtures)
              item.fixture.fixtureId: _teams(item),
          },
          onOpenAll: () => onNavigate(AdminSection.audit),
        ),
      ],
    );
  }
}

// NKadm04a_05
/// The red bar over the page while something stops players: what, in words,
/// and the way to the owners' center.
class _EmergencyBar extends StatelessWidget {
  const _EmergencyBar({required this.lines, required this.onTap});

  final List<String> lines;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final Color ink = context.scheme.onError;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: t.errorFill,
          borderRadius: AppRadius.brCard,
          child: InkWell(
            key: const Key('admin.dashboard.emergency'),
            borderRadius: AppRadius.brCard,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: <Widget>[
                  Icon(Icons.warning_amber_rounded, color: ink),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final String line in lines)
                          Text(
                            line,
                            style: context.text.bodyMedium?.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ForwardChevron(color: ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «يحتاج تدخلك»: one row per thing waiting, by severity, three at first and
/// the rest behind «عرض الكل»; a calm line when nothing waits; a plain
/// «تعذّر التحقق» for a source that could not be read.
class _NeedsAttention extends StatefulWidget {
  const _NeedsAttention({
    required this.awaitingResult,
    required this.attention,
    required this.support,
    required this.month,
    required this.mode,
    required this.switches,
    required this.onNavigate,
  });

  final int awaitingResult;

  /// The errors; null for an admin without an owner seat, as [mode] and
  /// [switches] are.
  final AsyncValue<AdminAttention>? attention;
  final AsyncValue<int?> support;
  final AsyncValue<AdminMonthPulse> month;
  final AsyncValue<AppModeDto>? mode;
  final AsyncValue<OwnerSwitchesDto>? switches;
  final ValueChanged<AdminSection> onNavigate;

  @override
  State<_NeedsAttention> createState() => _NeedsAttentionState();
}

class _NeedsAttentionState extends State<_NeedsAttention> {
  static const int _shown = 3;

  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final List<Widget> rows = <Widget>[];
    final List<String> unchecked = <String>[];
    bool loading = false;

    // The error is asked first: a read being retried is a failed one.
    void read<T>(
      AsyncValue<T>? source,
      String name,
      void Function(T value) use,
    ) {
      if (source == null) return;
      if (source.hasError) {
        unchecked.add(name);
      } else if (source.hasValue) {
        use(source.requireValue);
      } else {
        loading = true;
      }
    }

    void row(
      String id,
      IconData icon,
      String label,
      int count,
      AdminSection section, {
      bool alarm = false,
    }) {
      if (count <= 0) return;
      rows.add(
        _AttentionRow(
          key: Key('admin.dashboard.attention.$id'),
          icon: icon,
          label: label,
          count: count,
          alarm: alarm,
          onTap: () => widget.onNavigate(section),
        ),
      );
    }

    row(
      'results',
      Icons.scoreboard_rounded,
      'مباريات انتهت بلا نتيجة',
      widget.awaitingResult,
      AdminSection.resultsScoring,
    );
    read<AdminAttention>(widget.attention, 'الأخطاء', (value) {
      final int? critical = value.criticalErrors;
      if (critical == null) {
        unchecked.add('الأخطاء');
        return;
      }
      row(
        'errors',
        Icons.bug_report_rounded,
        'أخطاء حرجة',
        critical,
        AdminSection.errorLog,
        alarm: true,
      );
    });
    read<int?>(widget.support, 'الدعم', (value) {
      if (value == null) {
        unchecked.add('الدعم');
        return;
      }
      row(
        'support',
        Icons.support_agent_rounded,
        'رسائل دعم غير مقروءة',
        value,
        AdminSection.support,
      );
    });
    read<AdminMonthPulse>(widget.month, 'التتويج', (value) {
      row(
        'crowning',
        Icons.emoji_events_rounded,
        'أشهر انتهت بلا تتويج',
        value.uncrowned.length,
        AdminSection.champions,
      );
    });
    // The bar above draws these two; here they only say when they failed.
    read<AppModeDto>(widget.mode, 'وضع التطبيق', (_) {});
    read<OwnerSwitchesDto>(widget.switches, 'المفاتيح', (_) {});

    return AdminCard(
      key: const Key('admin.dashboard.attention'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdminSectionHeader(title: 'يحتاج تدخلك'),
          ...(_all ? rows : rows.take(_shown)),
          if (rows.length > _shown)
            TextButton(
              key: const Key('admin.dashboard.attention.more'),
              style: TextButton.styleFrom(foregroundColor: t.primaryText),
              onPressed: () => setState(() => _all = !_all),
              child: Text(_all ? 'عرض أقل' : 'عرض الكل (${rows.length})'),
            ),
          if (loading) const LinearProgressIndicator(),
          if (rows.isEmpty && unchecked.isEmpty && !loading)
            Row(
              key: const Key('admin.dashboard.attention.clear'),
              children: [
                Icon(Icons.check_circle_rounded, color: t.success),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'لا شيء ينتظرك الآن',
                    style: context.text.bodyMedium?.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          if (unchecked.isNotEmpty)
            Padding(
              key: const Key('admin.dashboard.attention.unchecked'),
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: t.error),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'تعذّر التحقق من ${unchecked.join(' و')}',
                      style: context.text.bodyMedium?.copyWith(
                        color: t.textSecondary,
                      ),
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

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.onTap,
    this.alarm = false,
  });

  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onTap;

  /// The count on a red ground: the critical errors alone.
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final Widget number = Text(
      '$count',
      style: context.text.titleMedium?.copyWith(
        color: alarm ? context.scheme.onError : t.textPrimary,
        fontWeight: FontWeight.w800,
      ),
    );
    // A ListTile paints its ink on the nearest Material; the card's own
    // background would hide it, so the tile gets a Material of its own.
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: alarm ? t.error : t.gold),
        title: Text(
          label,
          style: context.text.bodyMedium?.copyWith(color: t.textPrimary),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (alarm)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: t.errorFill,
                  borderRadius: AppRadius.brSm,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  child: number,
                ),
              )
            else
              number,
            const SizedBox(width: AppSpacing.xs),
            ForwardChevron(color: t.textSecondary),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

/// A text button that opens a section: the label, then the forward chevron
/// (left in Arabic, see [ForwardChevron]).
///
/// [buttonKey] is on the button itself, not on the full-width [Align]
/// around it: a tap at the Align's centre lands on empty card.
class _OpenButton extends StatelessWidget {
  const _OpenButton({
    required this.buttonKey,
    required this.label,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: TextButton(
        key: buttonKey,
        style: TextButton.styleFrom(foregroundColor: t.primaryText),
        onPressed: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Flexible: at large text sizes the label wraps instead of
            // pushing the chevron past the card's edge.
            Flexible(child: Text(label)),
            const SizedBox(width: AppSpacing.xs),
            ForwardChevron(color: t.primaryText, size: 18),
          ],
        ),
      ),
    );
  }
}

/// One tap to the daily jobs (script 124: quick): recording a result, the
/// matches, a notification to the players, the players. No title: the
/// four tiles say what they open.
class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onNavigate});

  final ValueChanged<AdminSection> onNavigate;

  static const List<(AdminSection, String)> _actions = <(AdminSection, String)>[
    (AdminSection.resultsScoring, 'إدخال نتيجة'),
    (AdminSection.fixtures, 'المباريات'),
    (AdminSection.announcements, 'إرسال إشعار'),
    (AdminSection.users, 'المستخدمون'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      key: const Key('admin.dashboard.quick'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (int i = 0; i < _actions.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: Key('admin.dashboard.quick.${_actions[i].$1.name}'),
                borderRadius: AppRadius.brCard,
                onTap: () => onNavigate(_actions[i].$1),
                child: AdminCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: AppSpacing.md,
                  ),
                  child: Column(
                    children: <Widget>[
                      Icon(_actions[i].$1.icon, color: t.primary),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _actions[i].$2,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelMedium?.copyWith(
                          color: t.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// «مباريات اليوم»: the Riyadh day's matches, each with its kickoff in the
/// reader's time and where it stands.
class _TodayFixtures extends StatelessWidget {
  const _TodayFixtures({
    required this.fixtures,
    required this.now,
    required this.onOpenAll,
  });

  final List<CurrentMonthFixtureItemDto> fixtures;
  final DateTime now;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AdminCard(
      key: const Key('admin.dashboard.today'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // NKadm04b_04
          const AdminSectionHeader(title: 'اليوم'),
          if (fixtures.isEmpty)
            const AdminEmptyState(
              icon: Icons.sports_soccer_outlined,
              title: 'لا مباريات اليوم',
            )
          else
            for (final CurrentMonthFixtureItemDto item in fixtures) ...<Widget>[
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  key: Key('admin.dashboard.today.${item.fixture.fixtureId}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.sports_soccer_rounded, color: t.primary),
                  title: Text(
                    _teams(item),
                    style: context.text.bodyMedium?.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    '${_kickoffText(context, item)} · '
                    '${fixturePhaseLabel(item, now)}',
                    style: context.text.bodySmall?.copyWith(
                      color: t.textSecondary,
                    ),
                  ),
                ),
              ),
              // NKadm04b_05: only a match that is over takes its result here.
              if (!_hasResult(item) && _isOver(item, now))
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.tonal(
                    key: Key(
                      'admin.dashboard.today.result.${item.fixture.fixtureId}',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => unawaited(_enterResult(context, item)),
                    child: const Text('النتيجة'),
                  ),
                ),
            ],
          _OpenButton(
            buttonKey: const Key('admin.dashboard.today.all'),
            label: 'كل المباريات',
            onTap: onOpenAll,
          ),
        ],
      ),
    );
  }

  // NKadm04b_06
  Future<void> _enterResult(
    BuildContext context,
    CurrentMonthFixtureItemDto item,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? done = await showAdminResultSheet(context, item);
    if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
  }

  static String _kickoffText(
    BuildContext context,
    CurrentMonthFixtureItemDto item,
  ) {
    final String? raw = item.fixture.kickoffAt;
    return raw == null ? 'موعد غير محدد' : formatKickoffTime(context, raw);
  }
}

class _MetricData {
  const _MetricData({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.section,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final AdminSection section;
}

/// «نبض اللعبة»: four numbers, each opening where it comes from.
class _Pulse extends StatelessWidget {
  const _Pulse({
    required this.snapshot,
    required this.retention,
    required this.now,
    required this.onNavigate,
  });

  final AdminDashboardSnapshot snapshot;
  final AsyncValue<AdminRetentionDto> retention;
  final DateTime now;
  final ValueChanged<AdminSection> onNavigate;

  @override
  Widget build(BuildContext context) {
    final isMobile = AppBreakpoints.isMobile(context);
    final t = context.tokens;
    final String thisWeek = switch (retention) {
      AsyncData<AdminRetentionDto>(:final value) =>
        value.weeks.isEmpty ? '0' : '${value.weeks.first.activeUsers}',
      _ => '—',
    };
    final int upcoming = snapshot.currentMonthFixtures.where((item) {
      final DateTime? kickoff = _kickoff(item);
      // Test fixtures are not matches left to play.
      return kickoff != null &&
          !item.fixture.isTest &&
          kickoff.isAfter(now.toUtc());
    }).length;
    final cards = <_MetricData>[
      _MetricData(
        label: 'إجمالي اللاعبين',
        value: '${snapshot.totalUsers}',
        icon: Icons.people_alt_rounded,
        color: t.primary,
        section: AdminSection.users,
      ),
      _MetricData(
        label: 'لعبوا هذا الأسبوع',
        value: thisWeek,
        icon: Icons.insights_rounded,
        color: t.goldAccent,
        section: AdminSection.analytics,
      ),
      _MetricData(
        label: 'موقوفون',
        value: '${snapshot.suspendedUsers}',
        icon: Icons.block_rounded,
        color: t.error,
        section: AdminSection.users,
      ),
      _MetricData(
        label: 'مباريات متبقية هذا الشهر',
        value: '$upcoming',
        icon: Icons.schedule_rounded,
        color: t.primary,
        section: AdminSection.fixtures,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AdminSectionHeader(title: 'نبض اللعبة'),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = isMobile
                ? 2
                : constraints.maxWidth >= 1100
                ? 4
                : 2;
            final double width =
                (constraints.maxWidth - AppSpacing.md * (columns - 1)) /
                columns;
            // Rows of cards as tall as their tallest content: the cards keep
            // the grid's shape at normal text size and grow with larger text
            // instead of overflowing a fixed aspect ratio (UI-34).
            // script 124: compact -- the number beside its icon, half the
            // height the cards took.
            final double minHeight = width / (isMobile ? 2.4 : 3.2);
            return Column(
              key: const Key('admin.dashboard.metrics'),
              children: [
                for (int start = 0; start < cards.length; start += columns) ...[
                  if (start > 0) const SizedBox(height: AppSpacing.md),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = start; i < start + columns; i++) ...[
                          if (i > start) const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: i < cards.length
                                ? ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: minHeight,
                                    ),
                                    child: _MetricCard(
                                      data: cards[i],
                                      onTap: () => onNavigate(cards[i].section),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.data, required this.onTap});

  final _MetricData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return InkWell(
      key: Key('admin.dashboard.metric.${data.section.name}'),
      borderRadius: AppRadius.brCard,
      onTap: onTap,
      child: AdminCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(data.icon, color: data.color, size: 22),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    data.value,
                    style: context.text.headlineSmall?.copyWith(
                      color: t.textPrimary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    data.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelMedium?.copyWith(
                      color: t.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// «آخر الإجراءات»: the newest five, each a sentence with its time.
class _RecentActivity extends StatelessWidget {
  const _RecentActivity({
    required this.entries,
    required this.fixtureNames,
    required this.onOpenAll,
  });

  final List<AuditEntryDto> entries;
  final Map<String, String> fixtureNames;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AdminCard(
      key: const Key('admin.dashboard.activity'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdminSectionHeader(title: 'آخر الإجراءات'),
          if (entries.isEmpty)
            const AdminEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'لا توجد إجراءات مسجلة',
            )
          else
            for (final AuditEntryDto entry in entries.take(5))
              Padding(
                key: Key('admin.dashboard.activity.${entry.id}'),
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.history_rounded, size: 18, color: t.gold),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            auditSentence(entry, fixtureNames),
                            style: context.text.bodySmall?.copyWith(
                              color: t.textPrimary,
                            ),
                          ),
                          Text(
                            formatTimestamp(context, entry.occurredAt),
                            style: context.text.labelSmall?.copyWith(
                              color: t.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          _OpenButton(
            buttonKey: const Key('admin.dashboard.activity.all'),
            label: 'السجل كاملاً',
            onTap: onOpenAll,
          ),
        ],
      ),
    );
  }
}
