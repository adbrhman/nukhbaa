library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' as intl;

import '../../../core/design/app_spacing.dart';
import '../../../core/error/error_presenter.dart';
import '../../../l10n/app_localizations.dart';
import '../../competition/competition_providers.dart';
import '../../competition/leagues_providers.dart';
import '../../competition/month_label.dart';
import '../admin_providers.dart';
import 'add_league_dialog.dart';

/// The competition dropdown: reads the public catalogue
/// (`GET /competitions`, via `competitionListProvider`) and lets the admin
/// pick one. Purely a client-side convenience — a fixture aggregate carries
/// no competition reference (Axiom 3), so the selection only scopes which
/// team names suggestions show and which seasons/rounds load. Shared by the
/// fixtures and rounds sections.
class CompetitionPickerField extends ConsumerWidget {
  const CompetitionPickerField({
    super.key,
    required this.fieldKey,
    required this.label,
    required this.enabled,
    required this.selectedId,
    required this.onSelected,
  });

  final Key fieldKey;
  final String label;
  final bool enabled;
  final String? selectedId;
  final ValueChanged<CompetitionDto> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<CompetitionDto>> competitions = ref.watch(
      competitionListProvider,
    );
    return competitions.when(
      loading: () => DropdownButtonFormField<String>(
        key: fieldKey,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: const <DropdownMenuItem<String>>[],
        onChanged: null,
      ),
      error: (Object error, StackTrace stackTrace) => InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        child: Text(ErrorPresenter.messageOf(error)),
      ),
      data: (List<CompetitionDto> list) {
        final String? value = list.any((c) => c.id == selectedId)
            ? selectedId
            : null;
        return DropdownButtonFormField<String>(
          key: fieldKey,
          initialValue: value,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          items: <DropdownMenuItem<String>>[
            for (final CompetitionDto competition in list)
              DropdownMenuItem<String>(
                key: Key('admin.fixtures.competitionField.${competition.id}'),
                value: competition.id,
                child: Text(competition.name),
              ),
          ],
          onChanged: !enabled
              ? null
              : (String? id) {
                  final CompetitionDto? competition = list
                      .cast<CompetitionDto?>()
                      .firstWhere((c) => c?.id == id, orElse: () => null);
                  if (competition != null) onSelected(competition);
                },
        );
      },
    );
  }
}

/// قائمة الموسم المنسدلة (المسابقة ← الموسم). تعرض label الموسم وتُخرج id
/// فقط. مشتركة بين قسمي المباريات والجولات.
class SeasonPickerField extends ConsumerWidget {
  const SeasonPickerField({
    super.key,
    required this.competitionId,
    required this.enabled,
    required this.selectedId,
    required this.onSelected,
  });

  final String competitionId;
  final bool enabled;
  final String? selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final AsyncValue<List<SeasonDto>> seasons = ref.watch(
      competitionSeasonsProvider(competitionId),
    );
    return seasons.when(
      loading: () => const LinearProgressIndicator(),
      error: (Object error, StackTrace _) => InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.adminSelectSeasonLabel,
          border: const OutlineInputBorder(),
        ),
        child: Text(ErrorPresenter.messageOf(error)),
      ),
      data: (List<SeasonDto> list) {
        if (list.isEmpty) {
          return InputDecorator(
            decoration: InputDecoration(
              labelText: l10n.adminSelectSeasonLabel,
              border: const OutlineInputBorder(),
            ),
            child: Text(l10n.adminNoSeasonsHint),
          );
        }
        final String? value = list.any((s) => s.id == selectedId)
            ? selectedId
            : null;
        return DropdownButtonFormField<String>(
          key: Key('admin.fixtures.seasonField.$competitionId'),
          initialValue: value,
          decoration: InputDecoration(
            labelText: l10n.adminSelectSeasonLabel,
            border: const OutlineInputBorder(),
          ),
          items: <DropdownMenuItem<String>>[
            for (final SeasonDto season in list)
              DropdownMenuItem<String>(
                key: Key('admin.fixtures.seasonField.${season.id}'),
                value: season.id,
                child: Text(monthLabelFromStored(season.label)),
              ),
          ],
          onChanged: !enabled
              ? null
              : (String? id) {
                  if (id != null) onSelected(id);
                },
        );
      },
    );
  }
}

// NKadm05aa_07
const List<String> _monthNames = <String>[
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// A stored `MM/YYYY` label as the month's name and year: «ديسمبر 2026».
/// Anything else is shown as it is.
String adminMonthName(String stored) {
  final List<String> parts = stored.split('/');
  final int? month = parts.length == 2 ? int.tryParse(parts.first) : null;
  final int? year = parts.length == 2 ? int.tryParse(parts.last) : null;
  if (month == null || year == null || month < 1 || month > 12) return stored;
  return '${_monthNames[month - 1]} $year';
}

/// منتقي الشهر: يقرأ `GET /months` (`monthlySeasonsProvider`) ويعرض الأشهر
/// من الأحدث. المسابقة شهر تقويمي، فهذا هو الاختيار الوحيد الذي يحدّد أين
/// تُودَع المباراة — لا مسابقة ولا موسم دوري.
class MonthPickerField extends ConsumerWidget {
  const MonthPickerField({
    super.key,
    required this.enabled,
    required this.selectedId,
    required this.onSelected,
    this.labelOf,
  });

  final bool enabled;
  final String? selectedId;
  final ValueChanged<SeasonDto> onSelected;

  // NKadm05aa_08
  /// How a month is named here; [monthLabel] when null.
  final String Function(String stored)? labelOf;

  /// Renders a stored `MM/YYYY` label the way the app names a month
  /// everywhere else: `09/2026` → `شهر 9`. Anything not in that shape is
  /// shown verbatim rather than mangled — the read only ever returns
  /// `MM/YYYY`, so an unexpected label is worth seeing as it is.
  static String monthLabel(String stored) => monthLabelFromStored(stored);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final AsyncValue<List<SeasonDto>> months = ref.watch(
      monthlySeasonsProvider,
    );
    return months.when(
      loading: () => const LinearProgressIndicator(),
      error: (Object error, StackTrace _) => InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.adminSelectMonthLabel,
          border: const OutlineInputBorder(),
        ),
        child: Text(ErrorPresenter.messageOf(error)),
      ),
      data: (List<SeasonDto> list) {
        if (list.isEmpty) {
          return InputDecorator(
            decoration: InputDecoration(
              labelText: l10n.adminSelectMonthLabel,
              border: const OutlineInputBorder(),
            ),
            child: Text(l10n.adminNoMonthsHint),
          );
        }
        final String? value = list.any((SeasonDto s) => s.id == selectedId)
            ? selectedId
            : null;
        return DropdownButtonFormField<String>(
          key: const Key('admin.fixtures.monthField.field'),
          // NKadm05aa_11: a long name at large text takes the field's width.
          isExpanded: true,
          initialValue: value,
          decoration: InputDecoration(
            labelText: l10n.adminSelectMonthLabel,
            border: const OutlineInputBorder(),
          ),
          items: <DropdownMenuItem<String>>[
            for (final SeasonDto month in list)
              DropdownMenuItem<String>(
                key: Key('admin.fixtures.monthField.${month.id}'),
                value: month.id,
                // NKadm05aa_09
                child: Text(
                  (labelOf ?? monthLabel)(month.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: !enabled
              ? null
              : (String? id) {
                  if (id == null) return;
                  onSelected(list.firstWhere((SeasonDto s) => s.id == id));
                },
        );
      },
    );
  }
}

/// منتقي الدوري: يقرأ `GET /leagues` (`leagueCatalogProvider`). اختياره
/// إلزامي في نموذج الإضافة — هو ما يُسمّي المباراة في شاشة المباريات وما
/// يحصر قائمتَي الفريقين في أندية ذلك الدوري وحدها.
///
/// آخر خانة فيه «دوري جديد» (script 139): تفتح [showAddLeagueDialog]، ويُختار
/// الدوري المضاف للمباراة. إن أُلغيت عاد المنتقي إلى ما كان عليه.
class LeaguePickerField extends ConsumerStatefulWidget {
  const LeaguePickerField({
    super.key,
    required this.enabled,
    required this.selectedId,
    required this.onSelected,
  });

  final bool enabled;
  final String? selectedId;
  final ValueChanged<LeagueDto> onSelected;

  @override
  ConsumerState<LeaguePickerField> createState() => _LeaguePickerFieldState();
}

class _LeaguePickerFieldState extends ConsumerState<LeaguePickerField> {
  /// Bumped after the «دوري جديد» entry is picked: the field is built anew
  /// from [LeaguePickerField.selectedId], so it never stays on the entry.
  int _generation = 0;

  Future<void> _addLeague(List<LeagueDto> catalog) async {
    final LeagueDto? added = await showAddLeagueDialog(
      context,
      catalog: catalog,
    );
    if (!mounted) return;
    setState(() => _generation++);
    if (added != null) widget.onSelected(added);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final AsyncValue<List<LeagueDto>> leagues = ref.watch(
      leagueCatalogProvider,
    );
    return leagues.when(
      loading: () => const LinearProgressIndicator(),
      error: (Object error, StackTrace _) => InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.adminSelectLeagueLabel,
          border: const OutlineInputBorder(),
        ),
        child: Text(ErrorPresenter.messageOf(error)),
      ),
      data: (List<LeagueDto> list) {
        if (list.isEmpty) {
          return InputDecorator(
            decoration: InputDecoration(
              labelText: l10n.adminSelectLeagueLabel,
              border: const OutlineInputBorder(),
            ),
            child: Text(l10n.adminNoLeaguesHint),
          );
        }
        final String? value =
            list.any((LeagueDto l) => l.id == widget.selectedId)
            ? widget.selectedId
            : null;
        return KeyedSubtree(
          key: ValueKey<int>(_generation),
          child: DropdownButtonFormField<String>(
            key: const Key('admin.fixtures.leagueField.field'),
            initialValue: value,
            decoration: InputDecoration(
              labelText: l10n.adminSelectLeagueLabel,
              border: const OutlineInputBorder(),
            ),
            items: <DropdownMenuItem<String>>[
              for (final LeagueDto league in list)
                DropdownMenuItem<String>(
                  key: Key('admin.fixtures.leagueField.${league.id}'),
                  value: league.id,
                  child: Text(league.name),
                ),
              const DropdownMenuItem<String>(
                key: Key('admin.fixtures.leagueField.new'),
                value: newLeagueEntryValue,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.add_circle_outline, size: 18),
                    SizedBox(width: AppSpacing.sm),
                    Flexible(child: Text('دوري جديد')),
                  ],
                ),
              ),
            ],
            onChanged: !widget.enabled
                ? null
                : (String? id) async {
                    if (id == null) return;
                    if (id == newLeagueEntryValue) {
                      await _addLeague(list);
                      return;
                    }
                    widget.onSelected(
                      list.firstWhere((LeagueDto l) => l.id == id),
                    );
                  },
          ),
        );
      },
    );
  }
}

/// The word a hidden fixture carries in the admin's lists (migration 0098).
const String adminFixtureHiddenLabel = 'مخفية';

/// The word a test fixture carries in the admin's lists (migration 0098).
const String adminFixtureTestLabel = 'تجريبية';

/// قائمة المباراة المنسدلة (الموسم ← المباراة مباشرة، بلا Round — Axiom 4
/// Amendment). تعرض الفريقين — أو تنويهاً عند نقص بيانات الهوية — وتُخرج
/// fixtureId فقط، بلا إدخال UUID يدوي. [keyPrefix] يُميّز مفاتيح الودجت بين
/// الأقسام المختلفة التي تستخدم هذا المنتقي.
class SeasonFixturePickerField extends ConsumerWidget {
  const SeasonFixturePickerField({
    super.key,
    required this.keyPrefix,
    required this.seasonId,
    required this.enabled,
    required this.selectedId,
    required this.onSelected,
  });

  final String keyPrefix;
  final String seasonId;
  final bool enabled;
  final String? selectedId;
  final ValueChanged<SeasonFixtureCardDto> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // The admin's read: hidden fixtures too, so one can be corrected or
    // settled while the players do not see it (migration 0098).
    final AsyncValue<List<SeasonFixtureCardDto>> fixtures = ref.watch(
      adminSeasonFixturesProvider(seasonId),
    );
    return fixtures.when(
      loading: () => const LinearProgressIndicator(),
      error: (Object error, StackTrace _) => InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.adminSelectFixtureLabel,
          border: const OutlineInputBorder(),
        ),
        child: Text(ErrorPresenter.messageOf(error)),
      ),
      data: (List<SeasonFixtureCardDto> list) {
        if (list.isEmpty) {
          return InputDecorator(
            decoration: InputDecoration(
              labelText: l10n.adminSelectFixtureLabel,
              border: const OutlineInputBorder(),
            ),
            child: Text(l10n.adminNoSeasonFixturesHint),
          );
        }
        final String? value = list.any((f) => f.fixtureId == selectedId)
            ? selectedId
            : null;
        // Newest first, under a day header: an admin settles today's and
        // yesterday's matches, and a flat month-long list buried them.
        final List<SeasonFixtureCardDto> ordered = <SeasonFixtureCardDto>[
          ...list,
        ]..sort((a, b) => _kickoffOf(b).compareTo(_kickoffOf(a)));
        final String locale = Localizations.localeOf(context).toString();
        final intl.DateFormat dayFormat = intl.DateFormat(
          'EEEE d MMMM',
          locale,
        );
        // NK299_16 Riyadh's 24-hour clock (script 299).
        final intl.DateFormat timeFormat = intl.DateFormat.Hm(locale);
        final List<DropdownMenuItem<String>> items =
            <DropdownMenuItem<String>>[];
        String? currentDay;
        for (final SeasonFixtureCardDto fixture in ordered) {
          final DateTime? kickoff = _kickoffLocal(fixture);
          final String day = kickoff == null
              ? l10n.adminFixtureIncompleteDataLabel
              : dayFormat.format(kickoff);
          if (day != currentDay) {
            currentDay = day;
            items.add(
              DropdownMenuItem<String>(
                enabled: false,
                value: '$keyPrefix.day.$day',
                child: Text(
                  day,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            );
          }
          items.add(
            DropdownMenuItem<String>(
              key: Key('$keyPrefix.fixtureField.${fixture.fixtureId}'),
              value: fixture.fixtureId,
              child: Text(
                kickoff == null
                    ? _fixtureLabel(fixture, l10n)
                    : '${timeFormat.format(kickoff)} - '
                          '${_fixtureLabel(fixture, l10n)}',
              ),
            ),
          );
        }
        return DropdownButtonFormField<String>(
          key: Key('$keyPrefix.fixtureField'),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l10n.adminSelectFixtureLabel,
            border: const OutlineInputBorder(),
          ),
          items: items,
          onChanged: !enabled
              ? null
              : (String? id) {
                  if (id == null) return;
                  final SeasonFixtureCardDto fixture = list.firstWhere(
                    (f) => f.fixtureId == id,
                  );
                  onSelected(fixture);
                },
        );
      },
    );
  }

  /// The kickoff on Riyadh's clock, or null when the schedule carries none.
  static DateTime? _kickoffLocal(SeasonFixtureCardDto fixture) {
    final String? raw = fixture.kickoffAt;
    if (raw == null) {
      return null;
    }
    return DateTime.tryParse(raw)?.toUtc().add(const Duration(hours: 3));
  }

  /// Sort key; a fixture with no kickoff sorts to the bottom.
  static DateTime _kickoffOf(SeasonFixtureCardDto fixture) =>
      _kickoffLocal(fixture) ?? DateTime.utc(1970);

  String _fixtureLabel(SeasonFixtureCardDto fixture, AppLocalizations l10n) {
    final String? home = fixture.homeTeam;
    final String? away = fixture.awayTeam;
    if (home == null || away == null) {
      return l10n.adminFixtureIncompleteDataLabel;
    }
    final String flags = [
      if (fixture.hidden) adminFixtureHiddenLabel,
      if (fixture.isTest) adminFixtureTestLabel,
    ].map((String flag) => ' ($flag)').join();
    return '$home × $away$flags';
  }
}
