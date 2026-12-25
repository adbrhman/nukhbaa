library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
// NKadm08_11
import '../../../../core/time/riyadh_clock.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../competition/competition_providers.dart';
import '../../admin_providers.dart';
// NKadm08_12
import '../../widgets/admin_pickers.dart';
import '../../widgets/admin_ui_kit.dart';

/// قسم "المسابقات الشهرية" في لوحة الأدمن (خطة قسم 9).
///
/// الدفعة الأولى: عرض قراءة فقط — قائمة المسابقات العامة
/// (`competitionListProvider`) وحالة الموسم الحالي لكل واحدة
/// (`currentSeasonProvider`، `GET /competitions/{id}/seasons/current`).
/// الدفعة الثانية (هذه): نموذج إنشاء مسابقة (`CreateCompetitionController`).
/// Start Season لكل مسابقة لا يزال غير مربوط — يُضاف في دفعة لاحقة منفصلة.
class AdminMonthlyCompetitionsSection extends ConsumerWidget {
  const AdminMonthlyCompetitionsSection({super.key, this.now});

  // NKadm08_13
  /// The clock the month to open is read from; null reads the real time.
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<List<CompetitionDto>> state = ref.watch(
      competitionListProvider,
    );

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminSectionHeader(title: l10n.adminMonthlyCompetitionsTab),
          switch (state) {
            AsyncData<List<CompetitionDto>>(:final value) when value.isEmpty =>
              AdminEmptyState(
                icon: Icons.calendar_month_rounded,
                title: l10n.adminMonthlyCompetitionsEmpty,
              ),
            AsyncData<List<CompetitionDto>>(:final value) => AdminCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (int i = 0; i < value.length; i++) ...[
                    // NKadm08_14
                    _CompetitionCurrentSeasonRow(
                      competition: value[i],
                      now: now,
                    ),
                    if (i != value.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            ),
            AsyncError(:final error) => AdminErrorBanner(
              message: ErrorPresenter.messageOf(error),
            ),
            _ => const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          },
          const SizedBox(height: AppSpacing.lg),
          const _CreateCompetitionForm(),
        ],
      ),
    );
  }
}

/// نموذج إنشاء مسابقة جديدة (`CreateCompetition`، `POST /competitions`).
///
/// `format` ثابت على `football_scoreline` — القيمة الوحيدة الموجودة في
/// [FormatType] حاليًا (لا اختيار في الواجهة له إلى أن يُضاف تنسيق آخر).
class _CreateCompetitionForm extends ConsumerStatefulWidget {
  const _CreateCompetitionForm();

  @override
  ConsumerState<_CreateCompetitionForm> createState() =>
      _CreateCompetitionFormState();
}

class _CreateCompetitionFormState
    extends ConsumerState<_CreateCompetitionForm> {
  final TextEditingController _nameController = TextEditingController();
  String _visibility = 'public';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final String name = _nameController.text.trim();
    if (name.isEmpty) return;
    ref
        .read(createCompetitionControllerProvider.notifier)
        .create(
          name: name,
          format: 'football_scoreline',
          visibility: _visibility,
        );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<CompetitionDto>? state = ref.watch(
      createCompetitionControllerProvider,
    );
    final bool inFlight = state is AsyncLoading<CompetitionDto>;

    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminSectionHeader(title: l10n.adminCreateCompetitionSectionTitle),
          AdminTextField(
            key: const Key('admin.monthlyCompetitions.nameField'),
            controller: _nameController,
            hint: l10n.adminCompetitionNameLabel,
            enabled: !inFlight,
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String>(
            key: const Key('admin.monthlyCompetitions.visibilityField'),
            initialValue: _visibility,
            decoration: InputDecoration(labelText: l10n.adminVisibilityLabel),
            items: [
              DropdownMenuItem(
                value: 'public',
                child: Text(l10n.adminVisibilityPublicLabel),
              ),
              DropdownMenuItem(
                value: 'private',
                child: Text(l10n.adminVisibilityPrivateLabel),
              ),
            ],
            onChanged: inFlight
                ? null
                : (String? value) {
                    if (value != null) setState(() => _visibility = value);
                  },
          ),
          const SizedBox(height: AppSpacing.md),
          if (state is AsyncError<CompetitionDto>)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: AdminErrorBanner(
                message: ErrorPresenter.messageOf(state.error),
              ),
            ),
          if (state is AsyncData<CompetitionDto>)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Text(
                l10n.adminCreateCompetitionSuccess(state.value.name),
                key: const Key('admin.monthlyCompetitions.createSuccess'),
              ),
            ),
          AdminPrimaryButton(
            key: const Key('admin.monthlyCompetitions.createButton'),
            label: l10n.adminCreateCompetitionButton,
            loading: inFlight,
            onPressed: inFlight ? null : _submit,
          ),
        ],
      ),
    );
  }
}

/// نفس صيغة التسمية التي يولّدها `StartSeason` على الخادم: `MM/YYYY`.
String _targetSeasonLabel(DateTime month) =>
    '${month.month.toString().padLeft(2, '0')}/${month.year}';

/// صف مسابقة واحدة + حالة موسمها الحالي (شهر تقويمي) + زر بدء الشهر التالي.
///
/// `StartSeasonController` (Section 9 -- Monthly Competitions) هو family
/// حسب `competitionId`: كل صف يملك حالة loading/success/error مستقلة تمامًا
/// عن بقية الصفوف. الزر يظهر بمجرد أن تُحسم حالة الموسم (`AsyncData`)، سواء
/// وُجد موسم نشط أم لا، ويستهدف الشهر التالي غير المفتوح -- حتى يمكن فتح
/// شهر 10 أثناء شهر 9 بدل انتظار اليوم الأول. التداخل يرفضه الـbackend
/// (قيد `seasons_no_overlap`).
class _CompetitionCurrentSeasonRow extends ConsumerWidget {
  const _CompetitionCurrentSeasonRow({required this.competition, this.now});

  final CompetitionDto competition;

  // NKadm08_15
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens t = context.tokens;
    final AsyncValue<SeasonDto?> seasonState = ref.watch(
      currentSeasonProvider(competition.id),
    );
    final AsyncValue<SeasonDto>? startState = ref.watch(
      startSeasonControllerProvider(competition.id),
    );
    final bool starting = startState is AsyncLoading<SeasonDto>;

    // Seasons ARE calendar months, so the next month to open is the current
    // one when nothing is running, and the following one when this month's
    // season is already active. Showing the button in both cases is what
    // lets an admin open (say) 10/2026 during September instead of having to
    // be present on the 1st -- the day every season ends and the app would
    // otherwise show no fixtures to anyone. An accidental duplicate is
    // rejected by the `seasons_no_overlap` constraint, so the button stays
    // safe to press.
    final bool seasonStateResolved = seasonState is AsyncData<SeasonDto?>;
    final bool hasActiveSeason =
        seasonState is AsyncData<SeasonDto?> && seasonState.value != null;
    // NKadm08_16: the month that is running in Riyadh, where it turns three
    // hours before it does in UTC.
    final DateTime wall = RiyadhClock.wallOf((now ?? DateTime.now)());
    final DateTime targetMonth = hasActiveSeason
        ? DateTime.utc(wall.year, wall.month + 1)
        : DateTime.utc(wall.year, wall.month);
    final String targetSeasonLabel = _targetSeasonLabel(targetMonth);

    final Widget statusWidget = switch (seasonState) {
      AsyncData<SeasonDto?>(value: final SeasonDto season?) => Text(
        // NKadm08_17
        adminMonthName(season.label),
        style: context.text.labelMedium?.copyWith(
          color: t.primaryText,
          fontWeight: FontWeight.w700,
        ),
      ),
      AsyncData<SeasonDto?>() => Text(
        l10n.adminMonthlyCompetitionsNoActiveSeason,
        style: context.text.labelSmall?.copyWith(color: t.textMuted),
      ),
      AsyncError() => Icon(
        Icons.error_outline_rounded,
        color: t.error,
        size: 18,
      ),
      _ => const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    };

    // NKadm08_18: the state and the button each take their own line under the
    // name. `AdminListRow` gives `trailing` its natural width next to an
    // Expanded title, so anything wide there -- a month in words -- collapses
    // the title and runs past the edge.

    final Widget? startSeasonButton = seasonStateResolved
        ? AdminSecondaryButton(
            key: Key(
              'admin.monthlyCompetitions.startSeasonButton.${competition.id}',
            ),
            // NKadm08_19
            label:
                '${l10n.adminStartSeasonButton} '
                '${adminMonthName(targetSeasonLabel)}',
            loading: starting,
            onPressed: starting
                ? null
                : () {
                    ref
                        .read(
                          startSeasonControllerProvider(
                            competition.id,
                          ).notifier,
                        )
                        .start(
                          year: targetMonth.year,
                          month: targetMonth.month,
                        );
                  },
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminListRow(
          leadingIcon: Icons.emoji_events_outlined,
          leadingColor: t.primary,
          title: competition.name,
        ),
        // NKadm08_20
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.sm,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: statusWidget,
          ),
        ),
        if (startSeasonButton != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: startSeasonButton,
            ),
          ),
        if (startState is AsyncError<SeasonDto>)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: AdminErrorBanner(
              message: ErrorPresenter.messageOf(startState.error),
            ),
          ),
      ],
    );
  }
}
