/// قسم «المباريات»: كل ما يخصّ المباراة في مكان واحد.
///
/// الإضافة والتعديل والحذف والإخفاء أزرار هنا، لا أقسام مستقلة في القائمة:
/// قائمة مباريات الشهر، ومرشّح «الكل | ظاهرة | مخفية | تجريبية»، وإخفاء
/// مباراة أو إظهارها من ورقتها، وتحديد عدة مباريات (أو كل ما يعرضه
/// المرشّح) لإخفائها أو إظهارها دفعة واحدة بعد تأكيد.
///
/// الحماية في الخادم لا هنا (الترحيل 0098): المخفية لا تصل إلى لاعب ولا
/// تقبل توقّعًا ولا تُحتسب، والتجريبية لا يراها ولا يتوقّعها إلا مشرف ولا
/// تُحتسب لها نقاط أبدًا.
library;

// NKadm07b_10
import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' as intl;

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/time/riyadh_day_turnover.dart';
import '../../../../core/ui/app_badge.dart';
// NKadm05ba_01
import '../../widgets/admin_confirm_sheet.dart';
import '../../widgets/admin_fixture_sheet.dart';
import 'admin_predictions_section.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../competition/competition_providers.dart';
import '../../admin_providers.dart';
import '../../widgets/admin_pickers.dart';
import '../../widgets/admin_ui_kit.dart';
import '../../widgets/fixture_merge_dialog.dart';
import 'fixture_edit_section.dart';
import 'fixture_schedule_section.dart';

/// The four views of a month's fixtures.
enum AdminFixtureFilter {
  /// Every fixture of the month.
  all,

  /// What the players see: neither hidden nor a test.
  visible,

  /// Hidden by an admin.
  hidden,

  /// Test fixtures.
  test,
}

/// The chip label of [filter].
String adminFixtureFilterLabel(AdminFixtureFilter filter) => switch (filter) {
  AdminFixtureFilter.all => 'الكل',
  AdminFixtureFilter.visible => 'ظاهرة',
  AdminFixtureFilter.hidden => adminFixtureHiddenLabel,
  AdminFixtureFilter.test => adminFixtureTestLabel,
};

/// Whether [fixture] belongs in [filter]'s view.
bool adminFixtureFilterMatches(
  AdminFixtureFilter filter,
  SeasonFixtureCardDto fixture,
) => switch (filter) {
  AdminFixtureFilter.all => true,
  AdminFixtureFilter.visible => !fixture.hidden && !fixture.isTest,
  AdminFixtureFilter.hidden => fixture.hidden,
  AdminFixtureFilter.test => fixture.isTest,
};

/// The Riyadh day [fixture] kicks off on, as a day key
/// (`RiyadhDayTurnover.dayKeyOf`), or `null` when its kickoff is unknown:
/// the day the matches tab and the server count it on.
DateTime? adminFixtureDayOf(SeasonFixtureCardDto fixture) {
  final DateTime? kickoff = DateTime.tryParse(fixture.kickoffAt ?? '');
  return kickoff == null ? null : RiyadhDayTurnover.dayKeyOf(kickoff);
}

/// The key of [day]'s header in the matches list: `2026-10-12`, or `none`
/// for the fixtures with no kickoff.
String adminFixtureDayKey(DateTime? day) => day == null
    ? 'none'
    : '${day.year.toString().padLeft(4, '0')}-'
          '${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}';

// NKadm05aa_06
/// [text] as the search compares it: lower case, the alef forms, ى and ة
/// folded, and no harakat.
String adminSearchFold(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .trim();

/// Whether a team or the league of [fixture] holds [needle], already folded;
/// an empty one holds everything.
bool adminFixtureMatchesSearch(SeasonFixtureCardDto fixture, String needle) =>
    needle.isEmpty ||
    <String?>[
      fixture.homeTeam,
      fixture.awayTeam,
      fixture.leagueName,
    ].any((String? name) => adminSearchFold(name ?? '').contains(needle));

// NKadm07b_11
/// The month covering now, else the newest: the list opens on the month
/// the admin is working in without a tap.
String? adminDefaultMonth(List<SeasonDto> months) {
  if (months.isEmpty) return null;
  final DateTime now = DateTime.now().toUtc();
  for (final SeasonDto month in months) {
    if (!now.isBefore(month.startAt) && now.isBefore(month.endAt)) {
      return month.id;
    }
  }
  return months.first.id;
}

/// قسم «المباريات» في لوحة الأدمن.
class FixturesAdminSection extends ConsumerStatefulWidget {
  /// ينشئ القسم.
  const FixturesAdminSection({
    super.key,
    this.initialSeasonId,
    this.openFixtureId,
    this.initialSearch,
  });

  // NKadm07b_12
  /// The month listed first; the current one when null.
  final String? initialSeasonId;

  /// A match whose sheet opens as soon as it is listed.
  final String? openFixtureId;

  /// What the search box holds at first.
  final String? initialSearch;

  @override
  ConsumerState<FixturesAdminSection> createState() =>
      _FixturesAdminSectionState();
}

class _FixturesAdminSectionState extends ConsumerState<FixturesAdminSection> {
  /// The month the admin picked; until then, the current one.
  String? _pickedSeasonId;
  AdminFixtureFilter _filter = AdminFixtureFilter.all;
  final Set<String> _selected = <String>{};

  /// What the last merge did (script 95), shown above the list.
  String? _mergeMessage;

  // NKadm05aa_01
  /// What the search box holds.
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // NKadm07b_13
  String? _toOpen;

  @override
  void initState() {
    super.initState();
    _pickedSeasonId = widget.initialSeasonId;
    _toOpen = widget.openFixtureId;
    _query = widget.initialSearch ?? '';
    _search.text = _query;
  }

  /// Opens the sheet of the match asked for, once it is listed.
  void _openRequested(String seasonId, List<SeasonFixtureCardDto> all) {
    final String? id = _toOpen;
    if (id == null) return;
    _toOpen = null;
    for (final SeasonFixtureCardDto f in all) {
      if (f.fixtureId != id) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openSheet(seasonId, f));
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<SeasonDto> months =
        ref.watch(monthlySeasonsProvider).value ?? const <SeasonDto>[];
    final String? seasonId = _pickedSeasonId ?? adminDefaultMonth(months);
    final AsyncValue<FixtureVisibilityResultDto>? visibility = ref.watch(
      fixtureVisibilityControllerProvider,
    );
    final AsyncValue<bool>? removal = ref.watch(
      removeFixtureControllerProvider,
    );
    final bool busy =
        visibility is AsyncLoading<FixtureVisibilityResultDto> ||
        removal is AsyncLoading<bool>;

    // NKadm05aa_02: the add button floats over the list.
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ListView(
          key: const Key('admin.matches.list'),
          // Room under the last row for the button over it.
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            96,
          ),
          children: <Widget>[
            MonthPickerField(
              enabled: !busy,
              selectedId: seasonId,
              // NKadm08_06: the picker names months itself.
              onSelected: (SeasonDto month) => setState(() {
                _pickedSeasonId = month.id;
                _selected.clear();
              }),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const Key('admin.matches.search'),
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'ابحث باسم الفريق أو الدوري',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        key: const Key('admin.matches.search.clear'),
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() {
                            _query = '';
                            _selected.clear();
                          });
                        },
                      ),
                border: const OutlineInputBorder(),
              ),
              onChanged: (String value) => setState(() {
                _query = value;
                _selected.clear();
              }),
            ),
            const SizedBox(height: AppSpacing.md),
            if (visibility
                is AsyncError<FixtureVisibilityResultDto>) ...<Widget>[
              AdminErrorBanner(
                key: const Key('admin.matches.error'),
                message: ErrorPresenter.messageOf(visibility.error),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (visibility
                is AsyncData<FixtureVisibilityResultDto>) ...<Widget>[
              AdminSuccessBanner(
                key: const Key('admin.matches.result'),
                message: _visibilityMessage(visibility.value),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (_mergeMessage case final String merged) ...<Widget>[
              AdminSuccessBanner(
                key: const Key('admin.matches.mergeResult'),
                message: merged,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (removal is AsyncError<bool>) ...<Widget>[
              AdminErrorBanner(
                key: const Key('admin.matches.deleteError'),
                message: ErrorPresenter.messageOf(removal.error),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (seasonId != null) _fixtures(context, seasonId, busy),
          ],
        ),
        PositionedDirectional(
          end: AppSpacing.lg,
          bottom: AppSpacing.lg,
          child: FloatingActionButton.extended(
            key: const Key('admin.matches.add'),
            onPressed: busy ? null : () => _openAdd(seasonId),
            icon: const Icon(Icons.add_rounded),
            label: const Text('إضافة مباراة'),
          ),
        ),
      ],
    );
  }

  Widget _fixtures(BuildContext context, String seasonId, bool busy) {
    final AsyncValue<List<SeasonFixtureCardDto>> fixtures = ref.watch(
      adminSeasonFixturesProvider(seasonId),
    );
    return fixtures.when(
      loading: () => const LinearProgressIndicator(),
      error: (Object error, StackTrace _) => AdminErrorBanner(
        key: const Key('admin.matches.loadError'),
        message: ErrorPresenter.messageOf(error),
      ),
      data: (List<SeasonFixtureCardDto> all) {
        // NKadm07b_14
        _openRequested(seasonId, all);
        // NKadm05aa_03: the search narrows the list and the chips' counts.
        final String needle = adminSearchFold(_query);
        final List<SeasonFixtureCardDto> found = <SeasonFixtureCardDto>[
          for (final SeasonFixtureCardDto f in all)
            if (adminFixtureMatchesSearch(f, needle)) f,
        ];
        final List<SeasonFixtureCardDto> shown = <SeasonFixtureCardDto>[
          for (final SeasonFixtureCardDto f in found)
            if (adminFixtureFilterMatches(_filter, f)) f,
        ]..sort((a, b) => _kickoffOf(b).compareTo(_kickoffOf(a)));
        final List<String> shownIds = <String>[
          for (final SeasonFixtureCardDto f in shown) f.fixtureId,
        ];
        final int selectedCount = shownIds.where(_selected.contains).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final AdminFixtureFilter filter
                    in AdminFixtureFilter.values)
                  ChoiceChip(
                    key: Key('admin.matches.filter.${filter.name}'),
                    label: Text(
                      '${adminFixtureFilterLabel(filter)} '
                      // NKadm05aa_04
                      '(${found.where((f) => adminFixtureFilterMatches(filter, f)).length})',
                    ),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() {
                      _filter = filter;
                      _selected.clear();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (shown.isEmpty)
              // NKadm05aa_05
              AdminEmptyState(
                icon: Icons.sports_soccer_outlined,
                title: needle.isEmpty
                    ? 'لا مباريات في هذا العرض'
                    : 'لا مباراة تطابق البحث',
              )
            else ...<Widget>[
              _SelectionBar(
                total: shown.length,
                selected: selectedCount,
                enabled: !busy,
                onSelectAll: (bool all) => setState(() {
                  if (all) {
                    _selected.addAll(shownIds);
                  } else {
                    _selected.removeAll(shownIds);
                  }
                }),
                onHide: () => _confirmBulk(seasonId, [
                  for (final f in shown)
                    if (_selected.contains(f.fixtureId)) f,
                ], hidden: true),
                onShow: () => _confirmBulk(seasonId, [
                  for (final f in shown)
                    if (_selected.contains(f.fixtureId)) f,
                ], hidden: false),
              ),
              const SizedBox(height: AppSpacing.sm),
              // Each Riyadh day under its own header, newest day first:
              // a month-long flat list buried one day's matches among the
              // others (requested 2026-10-11).
              for (final (int i, SeasonFixtureCardDto fixture)
                  in shown.indexed) ...<Widget>[
                if (i == 0 ||
                    adminFixtureDayOf(shown[i - 1]) !=
                        adminFixtureDayOf(fixture))
                  _DayHeader(
                    day: adminFixtureDayOf(fixture),
                    count: shown
                        .where(
                          (SeasonFixtureCardDto f) =>
                              adminFixtureDayOf(f) ==
                              adminFixtureDayOf(fixture),
                        )
                        .length,
                    first: i == 0,
                  ),
                _FixtureRow(
                  fixture: fixture,
                  selected: _selected.contains(fixture.fixtureId),
                  enabled: !busy,
                  onSelected: (bool value) => setState(() {
                    if (value) {
                      _selected.add(fixture.fixtureId);
                    } else {
                      _selected.remove(fixture.fixtureId);
                    }
                  }),
                  // NKadm05ba_02: the actions are in the match's sheet.
                  onOpen: () => _openSheet(seasonId, fixture),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ],
        );
      },
    );
  }

  static DateTime _kickoffOf(SeasonFixtureCardDto fixture) =>
      DateTime.tryParse(fixture.kickoffAt ?? '') ?? DateTime.utc(1970);

  static String _visibilityMessage(FixtureVisibilityResultDto result) {
    final int n = result.changed.length;
    if (n == 0) return 'لم يتغيّر شيء: المباريات المحددة على حالها أصلًا';
    return result.hidden
        ? 'أُخفيت $n من المباريات عن اللاعبين'
        : 'أُظهرت $n من المباريات للاعبين';
  }

  Future<void> _setHidden(
    String seasonId,
    List<String> fixtureIds, {
    required bool hidden,
  }) async {
    await ref
        .read(fixtureVisibilityControllerProvider.notifier)
        .setHidden(seasonId: seasonId, fixtureIds: fixtureIds, hidden: hidden);
    if (!mounted) return;
    if (ref.read(fixtureVisibilityControllerProvider)
        is AsyncData<FixtureVisibilityResultDto>) {
      setState(() => _selected.removeAll(fixtureIds));
    }
  }

  Future<void> _confirmBulk(
    String seasonId,
    List<SeasonFixtureCardDto> fixtures, {
    required bool hidden,
  }) async {
    if (fixtures.isEmpty) return;
    final String verb = hidden ? 'إخفاء' : 'إظهار';
    final List<String> names = <String>[
      for (final SeasonFixtureCardDto f in fixtures.take(5)) _title(f),
    ];
    final int rest = fixtures.length - names.length;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: const Key('admin.matches.bulkConfirm'),
        title: Text(
          fixtures.length == 1
              ? '$verb ${names.single}؟'
              : '$verb ${fixtures.length} من المباريات؟',
        ),
        content: Text(
          <String>[
            if (fixtures.length > 1) ...<String>[
              ...names,
              if (rest > 0) 'و$rest أخرى',
              '',
            ],
            hidden
                ? 'تختفي عن اللاعبين فورًا ولا تقبل توقّعات، ولا يُحذف شيء '
                      'من بياناتها.'
                : 'تعود إلى اللاعبين فورًا كما كانت.',
          ].join('\n'),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('admin.matches.bulkConfirm.cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            key: const Key('admin.matches.bulkConfirm.ok'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(verb),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _setHidden(seasonId, [
      for (final SeasonFixtureCardDto f in fixtures) f.fixtureId,
    ], hidden: hidden);
  }

  // NKadm05ba_03
  /// The match's sheet; what was picked there runs once it has closed.
  Future<void> _openSheet(String seasonId, SeasonFixtureCardDto fixture) async {
    final AdminFixtureAction? action = await showAdminFixtureSheet(
      context,
      fixtureId: fixture.fixtureId,
      title: _title(fixture),
      subtitle: _kickoffLine(context, fixture),
      hidden: fixture.hidden,
      // A test fixture is never merged (script 95).
      canMerge: !fixture.isTest,
    );
    if (action == null || !mounted) return;
    switch (action) {
      case AdminFixtureAction.edit:
        await _openEdit(seasonId, fixture);
      case AdminFixtureAction.predictions:
        await _openPredictions(fixture);
      case AdminFixtureAction.toggleHidden:
        // Hiding asks first, as a selection does (audit L-11); showing back
        // is harmless and immediate.
        if (fixture.hidden) {
          await _setHidden(seasonId, [fixture.fixtureId], hidden: false);
        } else {
          await _confirmBulk(seasonId, [fixture], hidden: true);
        }
      case AdminFixtureAction.merge:
        await _openMerge(seasonId, fixture);
      case AdminFixtureAction.delete:
        await _confirmDelete(seasonId, fixture);
    }
  }

  Future<void> _openPredictions(SeasonFixtureCardDto fixture) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _AdminSubPage(
            title: 'التوقعات',
            child: AdminFixturePredictionsView(
              fixtureId: fixture.fixtureId,
              title: _title(fixture),
            ),
          ),
        ),
      );

  Future<void> _confirmDelete(
    String seasonId,
    SeasonFixtureCardDto fixture,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // NKadm05ba_04
    final String? confirmed = await showAdminConfirmSheet(
      context,
      title: l10n.adminRemoveFixtureFromSeasonButton,
      impact: l10n.adminRemoveFixtureFromSeasonConfirm(
        fixture.homeTeam ?? '',
        fixture.awayTeam ?? '',
      ),
      confirmLabel: l10n.adminRemoveFixtureFromSeasonButton,
      destructive: true,
    );
    if (confirmed == null || !mounted) return;
    await ref
        .read(removeFixtureControllerProvider.notifier)
        .remove(seasonId: seasonId, fixtureId: fixture.fixtureId);
    if (!mounted) return;
    setState(() => _selected.remove(fixture.fixtureId));
  }

  /// Merges [fixture], a copy of a match, into the copy the admin keeps,
  /// then reloads every read that lists them.
  Future<void> _openMerge(String seasonId, SeasonFixtureCardDto fixture) async {
    final FixtureMergeReportDto? report = await showFixtureMergeDialog(
      context,
      fixture: fixture,
    );
    if (report == null || !mounted) return;
    invalidateMonthFixtures(ref, seasonId);
    setState(() {
      _mergeMessage = fixtureMergeResultMessage(report);
      _selected.remove(fixture.fixtureId);
    });
  }

  Future<void> _openAdd(String? seasonId) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _AdminSubPage(
        title: 'إضافة مباراة',
        child: FixtureScheduleSection(initialSeasonId: seasonId),
      ),
    ),
  );

  Future<void> _openEdit(String seasonId, SeasonFixtureCardDto fixture) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _AdminSubPage(
            title: 'تعديل مباراة',
            child: FixtureEditSection(
              initialSeasonId: seasonId,
              initialFixture: fixture,
            ),
          ),
        ),
      );
}

/// "home × away", or the incomplete-data word when a side is missing.
String _title(SeasonFixtureCardDto fixture) {
  final String? home = fixture.homeTeam;
  final String? away = fixture.awayTeam;
  if (home == null || away == null) return fixture.fixtureId;
  return '$home × $away';
}

/// A full page around an admin form opened from the matches list.
class _AdminSubPage extends StatelessWidget {
  const _AdminSubPage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.tokens.background,
      appBar: AppBar(title: Text(title)),
      body: SafeArea(child: child),
    );
  }
}

/// "Select all" over what the filter shows, and the bulk buttons.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.total,
    required this.selected,
    required this.enabled,
    required this.onSelectAll,
    required this.onHide,
    required this.onShow,
  });

  final int total;
  final int selected;
  final bool enabled;
  final ValueChanged<bool> onSelectAll;
  final VoidCallback onHide;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final bool? all = selected == 0 ? false : (selected == total ? true : null);
    return AdminCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Checkbox(
                key: const Key('admin.matches.selectAll'),
                semanticLabel: 'تحديد الكل',
                tristate: true,
                value: all,
                onChanged: enabled
                    ? (bool? _) => onSelectAll(selected < total)
                    : null,
              ),
              Expanded(
                child: Text(
                  selected == 0
                      ? 'تحديد الكل ($total)'
                      : 'المحدد: $selected من $total',
                ),
              ),
            ],
          ),
          if (selected > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: AdminSecondaryButton(
                      key: const Key('admin.matches.bulkHide'),
                      label: 'إخفاء ($selected)',
                      icon: Icons.visibility_off_outlined,
                      onPressed: enabled ? onHide : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AdminSecondaryButton(
                      key: const Key('admin.matches.bulkShow'),
                      label: 'إظهار ($selected)',
                      icon: Icons.visibility_outlined,
                      onPressed: enabled ? onShow : null,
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

/// The header over one Riyadh day's fixtures: the day and how many of the
/// view's fixtures it holds.
class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.count,
    required this.first,
  });

  /// The day key, or `null` for the fixtures with no kickoff.
  final DateTime? day;
  final int count;

  /// The list's first header sits right under the selection bar.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final DateTime? d = day;
    final String label = d == null
        ? 'بلا موعد'
        : intl.DateFormat(
            'EEEE d MMMM',
            Localizations.localeOf(context).toString(),
          ).format(d);
    return Padding(
      key: Key('admin.matches.day.${adminFixtureDayKey(d)}'),
      padding: EdgeInsets.only(
        top: first ? 0 : AppSpacing.md,
        bottom: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: t.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            '$count',
            style: context.text.bodySmall?.copyWith(color: t.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// The kickoff and the league under a match's name.
String _kickoffLine(BuildContext context, SeasonFixtureCardDto fixture) {
  final DateTime? kickoff = DateTime.tryParse(
    fixture.kickoffAt ?? '',
  )?.toUtc().add(const Duration(hours: 3));
  // NK299_11 Riyadh's 24-hour clock (script 299).
  final String? league = fixture.leagueName;
  if (kickoff == null) return league ?? '';
  final String locale = Localizations.localeOf(context).toString();
  final String when =
      '${intl.DateFormat('EEEE d MMMM', locale).format(kickoff)} - '
      '${intl.DateFormat.Hm(locale).format(kickoff)}';
  return league == null ? when : '$when · $league';
}

// NKadm05ba_05
/// One fixture of the list: a selection box, and its teams, kickoff and
/// flags; a tap on them opens its sheet (adm05ba).
class _FixtureRow extends StatelessWidget {
  const _FixtureRow({
    required this.fixture,
    required this.selected,
    required this.enabled,
    required this.onSelected,
    required this.onOpen,
  });

  final SeasonFixtureCardDto fixture;
  final bool selected;
  final bool enabled;
  final ValueChanged<bool> onSelected;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final String id = fixture.fixtureId;
    return AdminCard(
      key: Key('admin.matches.row.$id'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: <Widget>[
          Checkbox(
            key: Key('admin.matches.select.$id'),
            semanticLabel: _title(fixture),
            value: selected,
            onChanged: enabled
                ? (bool? value) => onSelected(value ?? false)
                : null,
          ),
          Expanded(
            // Transparent: the card's colour would hide the ink.
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: Key('admin.matches.open.$id'),
                onTap: enabled ? onOpen : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _title(fixture),
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: fixture.hidden
                                    ? t.textMuted
                                    : t.textPrimary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              _kickoffLine(context, fixture),
                              style: context.text.bodySmall?.copyWith(
                                color: t.textSecondary,
                              ),
                            ),
                            if (fixture.hidden || fixture.isTest)
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.xs,
                                ),
                                child: Wrap(
                                  spacing: AppSpacing.xs,
                                  runSpacing: AppSpacing.xs,
                                  children: <Widget>[
                                    if (fixture.hidden)
                                      const AppBadge(
                                        key: Key('admin.matches.hiddenBadge'),
                                        label: adminFixtureHiddenLabel,
                                        tone: AppBadgeTone.danger,
                                        icon: Icons.visibility_off_outlined,
                                      ),
                                    if (fixture.isTest)
                                      const AppBadge(
                                        key: Key('admin.matches.testBadge'),
                                        label: adminFixtureTestLabel,
                                        tone: AppBadgeTone.gold,
                                        icon: Icons.science_outlined,
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      Icon(Icons.more_vert_rounded, color: t.textSecondary),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
