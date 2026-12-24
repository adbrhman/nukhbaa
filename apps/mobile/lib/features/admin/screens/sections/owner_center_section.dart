/// مركز المالك (إعادة تصميم الإدارة، adm03a وadm03b): شاشة واحدة بلا
/// تبويبات. بحث بالاسم والمرادف، ثم بطاقة صحة النظام، ثم أربع مجموعات بصفوف
/// تفتح كل أداة في صفحتها. الأولى
/// «التشغيل والطوارئ» مفتوحة وتقرأ حالتها من الخادم، والبقية مطوية ولا تقرأ
/// شيئاً حتى تُفتح أداتها. صلاحية المقعد يفحصها من يرسم المركز، وتفحصها
/// صفحة الأداة أيضاً.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/ui/app_badge.dart';
import '../../../auth/session_controller.dart';
import '../../widgets/admin_ui_kit.dart';
import 'club_crests_section.dart';
import 'error_log_section.dart';
import 'hidden_accounts_section.dart';
import 'owner_admin_activity_section.dart';
import 'owner_admins_section.dart';
import 'owner_announcements_section.dart';
import 'owner_audit_section.dart';
import 'owner_friend_duels_section.dart';
import 'owner_h2h_section.dart';
import 'owner_health_card.dart';
import 'owner_switches_section.dart';
import 'password_reset_section.dart';
import 'person_links_section.dart';

/// One tool of the center: a row, and the page it opens. [live] names the
/// part whose state is the row's line; [note] is the line of any other row.
typedef _Tool = ({
  String id,
  String title,
  String? note,
  OwnerSwitchesPart? live,
  List<String> synonyms,
  IconData icon,
  Widget page,
});

typedef _Group = ({String id, String title, List<_Tool> tools});

/// The group that is open when the center is.
const String _runGroup = 'run';

const List<_Group> _groups = <_Group>[
  (
    id: _runGroup,
    title: 'التشغيل والطوارئ',
    tools: <_Tool>[
      (
        id: 'mode',
        title: 'وضع التطبيق',
        note: null,
        live: OwnerSwitchesPart.mode,
        synonyms: <String>['صيانة', 'قراءة فقط', 'مغلق', 'طوارئ', 'إيقاف'],
        icon: Icons.power_settings_new_rounded,
        page: OwnerSwitchesSection(part: OwnerSwitchesPart.mode),
      ),
      (
        id: 'play',
        title: 'التوقعات والتتويج',
        note: null,
        live: OwnerSwitchesPart.play,
        synonyms: <String>[
          'مفاتيح',
          'حفظ التوقعات',
          'تتويج الشهر',
          'تتويج الأسبوع',
          'بطل',
        ],
        icon: Icons.toggle_on_rounded,
        page: OwnerSwitchesSection(part: OwnerSwitchesPart.play),
      ),
      (
        id: 'h2hSwitches',
        title: 'مفاتيح المواجهات',
        note: null,
        live: OwnerSwitchesPart.h2h,
        synonyms: <String>[
          'دردشة',
          'جولات',
          'كأس',
          'تتويج الكأس',
          'المواجهات اليومية',
        ],
        icon: Icons.shield_rounded,
        page: OwnerSwitchesSection(part: OwnerSwitchesPart.h2h),
      ),
      (
        id: 'roomsSwitch',
        title: 'مفتاح تحدّي الغرف',
        note: null,
        live: OwnerSwitchesPart.rooms,
        synonyms: <String>['أصدقائي', 'الغرف'],
        icon: Icons.meeting_room_rounded,
        page: OwnerSwitchesSection(part: OwnerSwitchesPart.rooms),
      ),
      (
        id: 'release',
        title: 'إصدار التطبيق',
        note: 'أقل نسخة مسموحة',
        live: null,
        synonyms: <String>['تحديث', 'إجبار', 'APK', 'Play', 'النسخة'],
        icon: Icons.system_update_rounded,
        page: OwnerSwitchesSection(part: OwnerSwitchesPart.release),
      ),
    ],
  ),
  (
    id: 'content',
    title: 'المسابقات والمحتوى',
    tools: <_Tool>[
      (
        id: 'h2h',
        title: 'إدارة المواجهات',
        note: 'أقفال الجولات والكأس ومساراته',
        live: null,
        synonyms: <String>['دوري المواجهات', 'كأس', 'جولات', 'مسارات'],
        icon: Icons.emoji_events_rounded,
        page: OwnerH2hSection(),
      ),
      (
        id: 'rooms',
        title: 'الغرف',
        note: 'كل الغرف والموافقة عليها',
        live: null,
        synonyms: <String>['تحدّي الغرف', 'أصدقائي', 'موافقة'],
        icon: Icons.groups_rounded,
        page: OwnerFriendDuelsSection(),
      ),
      (
        id: 'crests',
        title: 'الشعارات',
        note: 'شعارات الأندية',
        live: null,
        synonyms: <String>['أندية', 'فرق', 'صور'],
        icon: Icons.image_rounded,
        page: ClubCrestsSection(),
      ),
      (
        id: 'announcements',
        title: 'مراجعة إشعارات المشرفين',
        note: 'ما ينتظر النشر أو الرفض',
        live: null,
        synonyms: <String>['إعلانات', 'نشر', 'رفض'],
        icon: Icons.campaign_rounded,
        page: OwnerAnnouncementsSection(),
      ),
    ],
  ),
  (
    id: 'staff',
    title: 'فريق العمل والأمان',
    tools: <_Tool>[
      (
        id: 'admins',
        title: 'المشرفون',
        note: 'الأدوار والجلسات',
        live: null,
        synonyms: <String>['ترقية', 'إشراف', 'صلاحيات', 'جلسات'],
        icon: Icons.manage_accounts_rounded,
        page: OwnerAdminsSection(),
      ),
      (
        id: 'activity',
        title: 'سجل المشرفين',
        note: 'ما عدّله المشرفون',
        live: null,
        synonyms: <String>['تعديلات', 'نشاط', 'تدقيق'],
        icon: Icons.history_rounded,
        page: OwnerAdminActivitySection(),
      ),
      (
        id: 'myAudit',
        title: 'سجلي',
        note: 'ما فعلته أنت',
        live: null,
        synonyms: <String>['سجل المالك', 'تدقيق'],
        icon: Icons.receipt_long_rounded,
        page: OwnerAuditSection(),
      ),
      (
        id: 'password',
        title: 'كلمة مرور مؤقتة',
        note: 'لمن فقد كلمة مروره',
        live: null,
        synonyms: <String>['كلمة السر', 'استعادة', 'دخول'],
        icon: Icons.password_rounded,
        page: PasswordResetSection(),
      ),
    ],
  ),
  (
    id: 'players',
    title: 'إدارة اللاعبين',
    tools: <_Tool>[
      (
        id: 'persons',
        title: 'الأشخاص المرتبطون',
        note: 'شخص واحد خلف عدة حسابات',
        live: null,
        synonyms: <String>['ربط', 'حساب ثان', 'مكرر'],
        icon: Icons.link_rounded,
        page: PersonLinksSection(),
      ),
      (
        id: 'hidden',
        title: 'الحسابات المخفية',
        note: 'خارج الترتيب والقرعة',
        live: null,
        synonyms: <String>['المخفيون', 'إخفاء', 'حظر من الترتيب'],
        icon: Icons.visibility_off_rounded,
        page: HiddenAccountsSection(),
      ),
    ],
  ),
];

/// Folds what an Arabic keyboard writes two ways (hamzas, alef maqsura, ta
/// marbuta, harakat, tatweel), so a search finds the word either way.
String ownerSearchText(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Whether every word of [query] (already folded) is in one of [names].
bool _matches(List<String> names, String query) {
  final String text = ownerSearchText(names.join(' '));
  return query.split(' ').every(text.contains);
}

// NKadm03b_02
/// What a search finds the health card by.
const List<String> _healthNames = <String>[
  'صحة النظام',
  'سجل الأخطاء',
  'حرجة',
  'متكررة',
  'جديدة',
  'التحليلات',
  'سجل التدقيق',
];

const String _loading = 'جارٍ التحميل…';
const String _failed = 'تعذّر التحميل';

/// A row's line, and the mark before its chevron when something is not as
/// usual. A read that failed says so: it is never drawn as «all on».
typedef _State = ({String? line, Widget? mark});

_State _stateOf(
  _Tool tool,
  AsyncValue<OwnerSwitchesDto> switches,
  AsyncValue<AppModeDto> mode,
) {
  final OwnerSwitchesPart? part = tool.live;
  if (part == null) return (line: tool.note, mark: null);
  if (part == OwnerSwitchesPart.mode) {
    return mode.when(
      loading: () => (line: _loading, mark: null),
      error: (Object error, StackTrace stack) => (line: _failed, mark: null),
      data: (AppModeDto data) => (
        line: ownerAppModeName(data.mode),
        mark: data.mode == AppModeDto.normal
            ? null
            : const AppBadge(label: 'صيانة', tone: AppBadgeTone.danger),
      ),
    );
  }
  return switches.when(
    loading: () => (line: _loading, mark: null),
    error: (Object error, StackTrace stack) => (line: _failed, mark: null),
    data: (OwnerSwitchesDto data) {
      final List<OwnerSwitchDto> lines = <OwnerSwitchDto>[
        for (final OwnerSwitchDto line in data.switches)
          if (ownerSwitchPartOf(line.key) == part) line,
      ];
      final List<String> off = <String>[
        for (final OwnerSwitchDto line in lines)
          if (!line.isOn) ownerSwitchName(line.key),
      ];
      if (lines.isEmpty) return (line: 'لا مفاتيح', mark: null);
      if (off.isNotEmpty) {
        return (
          line: 'موقوف: ${off.join('، ')}',
          mark: const AdminStatusPill(on: false),
        );
      }
      return (line: lines.length == 1 ? 'يعمل' : 'كلها تعمل', mark: null);
    },
  );
}

/// The owners' center.
class OwnerCenterSection extends ConsumerStatefulWidget {
  /// Creates the center.
  const OwnerCenterSection({super.key});

  @override
  ConsumerState<OwnerCenterSection> createState() => _OwnerCenterSectionState();
}

class _OwnerCenterSectionState extends ConsumerState<OwnerCenterSection> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _open = <String>{_runGroup};

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String group) => setState(() {
    if (!_open.remove(group)) _open.add(group);
  });

  Future<void> _openPage(String id, String title, Widget page) {
    FocusScope.of(context).unfocus();
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _OwnerToolPage(id: id, title: title, page: page),
      ),
    );
  }

  /// A page opened from the health card may change the errors, so their
  /// counts are read again on the way back.
  Future<void> _openFromHealth(String id, String title, Widget page) async {
    await _openPage(id, title, page);
    if (mounted) ref.invalidate(adminErrorLogProvider);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<OwnerSwitchesDto> switches = ref.watch(
      ownerSwitchesProvider,
    );
    final AsyncValue<AppModeDto> mode = ref.watch(ownerAppModeProvider);
    final AsyncValue<AdminErrorListDto> health = ref.watch(
      adminErrorLogProvider(ownerHealthQuery),
    );
    final String query = ownerSearchText(_search.text);
    final bool searching = query.isNotEmpty;
    final bool showHealth = !searching || _matches(_healthNames, query);
    final List<(_Group, List<_Tool>)> shown = <(_Group, List<_Tool>)>[
      for (final _Group group in _groups)
        (
          group,
          <_Tool>[
            for (final _Tool tool in group.tools)
              if (!searching ||
                  _matches(<String>[tool.title, ...tool.synonyms], query))
                tool,
          ],
        ),
    ];
    return ListView(
      key: const Key('admin.owner.center'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: <Widget>[
        AdminTextField(
          key: const Key('admin.owner.search'),
          controller: _search,
          hint: 'ابحث عن أداة',
          prefixIcon: Icons.search_rounded,
        ),
        const SizedBox(height: AppSpacing.md),
        if (showHealth) ...<Widget>[
          OwnerHealthCard(
            health: health,
            onRetry: () =>
                ref.invalidate(adminErrorLogProvider(ownerHealthQuery)),
            onOpen: (String id, String title, Widget page) =>
                unawaited(_openFromHealth(id, title, page)),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        for (final (_Group group, List<_Tool> tools) in shown)
          if (tools.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _GroupCard(
                group: group,
                tools: tools,
                // A search opens every group that has a match.
                expanded: searching || _open.contains(group.id),
                onToggle: searching ? null : () => _toggle(group.id),
                onOpen: (_Tool tool) =>
                    unawaited(_openPage(tool.id, tool.title, tool.page)),
                stateOf: (_Tool tool) => _stateOf(tool, switches, mode),
              ),
            ),
        if (!showHealth &&
            shown.every(((_Group, List<_Tool>) g) => g.$2.isEmpty))
          const AdminEmptyState(
            icon: Icons.search_off_rounded,
            title: 'لا أداة بهذا الاسم',
          ),
      ],
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.group,
    required this.tools,
    required this.expanded,
    required this.onToggle,
    required this.onOpen,
    required this.stateOf,
  });

  final _Group group;
  final List<_Tool> tools;
  final bool expanded;

  /// Null while searching: the groups stay open.
  final VoidCallback? onToggle;
  final ValueChanged<_Tool> onOpen;
  final _State Function(_Tool) stateOf;

  Widget _row(_Tool tool) {
    final _State state = stateOf(tool);
    return AdminSectionRow(
      key: Key('admin.owner.row.${tool.id}'),
      title: tool.title,
      icon: tool.icon,
      status: state.line,
      trailing: state.mark,
      onTap: () => onOpen(tool),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    return AdminCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MergeSemantics(
            child: Semantics(
              button: onToggle != null,
              expanded: expanded,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: Key('admin.owner.group.${group.id}'),
                  onTap: onToggle,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              group.title,
                              style: context.text.titleSmall?.copyWith(
                                color: t.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (onToggle != null)
                            Icon(
                              expanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              color: t.textSecondary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (expanded)
            for (final _Tool tool in tools) ...<Widget>[
              Divider(height: 1, color: t.border),
              _row(tool),
            ],
        ],
      ),
    );
  }
}

/// One tool on its own page; back returns to the center. It draws nothing for
/// a seat withdrawn while it shows.
class _OwnerToolPage extends ConsumerWidget {
  const _OwnerToolPage({
    required this.id,
    required this.title,
    required this.page,
  });

  final String id;
  final String title;
  final Widget page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool owner = isOwnerAdminSession(
      ref.watch(sessionControllerProvider).value,
    );
    return Scaffold(
      key: Key('admin.owner.page.$id'),
      backgroundColor: context.tokens.background,
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: owner
              ? page
              : const SizedBox.shrink(key: Key('admin.owner.none')),
        ),
      ),
    );
  }
}
