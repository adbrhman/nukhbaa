// The settings and manual run tab (imp05a), moved as it was.
part of 'h2h_admin_tabs.dart';

// ---------------------------------------------------------------------------
// الإعدادات

/// The settings, the days kept from automatic approval and a manual run of
/// the league's jobs.
class H2hAdminControlsTab extends ConsumerStatefulWidget {
  /// Creates the tab for the month containing [day] (the server's month
  /// when null), under [header].
  const H2hAdminControlsTab({
    super.key,
    required this.day,
    required this.header,
  });

  /// A day of the month shown, or null for the current one.
  final String? day;

  /// The dashboard's header, drawn first in the list.
  final List<Widget> header;

  @override
  ConsumerState<H2hAdminControlsTab> createState() =>
      _H2hAdminControlsTabState();
}

class _H2hAdminControlsTabState extends ConsumerState<H2hAdminControlsTab> {
  /// The admin's edits; null keeps what the server sent.
  bool? _auto;
  int? _lead;
  int? _days;
  bool _busy = false;

  /// Groups to add to the month open now.
  int _extraGroups = 1;

  void _reload() => ref.invalidate(adminH2hControlsProvider(widget.day));

  Future<void> _save(H2hSettingsDto settings) async {
    setState(() => _busy = true);
    final Result<H2hSettingsDto> result = await ref
        .read(adminApiProvider)
        .saveH2hSettings(
          H2hSettingsRequestDto(
            autoApprove: _auto ?? settings.autoApprove,
            leadHours: _lead ?? settings.leadHours,
            minActiveDays: _days ?? settings.minActiveDays,
          ),
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result is Ok<H2hSettingsDto>) {
        _auto = null;
        _lead = null;
        _days = null;
      }
    });
    _snack(context, switch (result) {
      Ok<H2hSettingsDto>() => 'حُفظت الإعدادات',
      Err<H2hSettingsDto>(:final error) => h2hAdminErrorMessage(error),
    });
    _reload();
  }

  Future<void> _toggleDay(H2hControlDayDto day) async {
    setState(() => _busy = true);
    final Result<bool> result = await ref
        .read(adminApiProvider)
        .setH2hDayExcluded(day: day.day, excluded: !day.excluded);
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(context, switch (result) {
      Ok<bool>() =>
        day.excluded
            ? 'عاد ${h2hDayLabel(day.day)} إلى الاعتماد التلقائي'
            : 'استُبعد ${h2hDayLabel(day.day)} من الاعتماد التلقائي',
      Err<bool>(:final error) => h2hAdminErrorMessage(error),
    });
    _reload();
  }

  Future<void> _runJobs() async {
    final bool sure = await _confirm(
      context,
      title: 'تشغيل مهام الدوري الآن',
      body:
          'يعتمد الخادم الأيام المستحقة ويجمّد الجولات التي بدأت ويغلق الشهر '
          'المنتهي ويجري قرعة الشهر الجديد إن حان وقتها، كما يفعل كل خمس '
          'دقائق. لا يتكرر شيء مرتين.',
      action: 'تشغيل',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    final Result<H2hJobsRunDto> result = await ref
        .read(adminApiProvider)
        .runH2hJobs();
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(context, switch (result) {
      Ok<H2hJobsRunDto>(:final value) =>
        'اعتُمدت ${value.approved} · جُمّدت ${value.locked} · أُغلق '
            '${value.closedMonths} شهر · مقاعد القرعة ${value.drawnSeats}',
      Err<H2hJobsRunDto>(:final error) => h2hAdminErrorMessage(error),
    });
    _reload();
    ref.invalidate(adminH2hRoundsProvider(widget.day));
  }

  Future<void> _addGroups() async {
    final int count = _extraGroups;
    final bool sure = await _confirm(
      context,
      title: 'إضافة مجموعات إلى الشهر الجاري',
      body:
          'عدد المجموعات: $count، حتى ${count * 20} لاعباً من المنتظرين، '
          'الأكثر مشاركة أولاً. لا يمكن التراجع عن الإضافة.',
      action: 'إضافة',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    final Result<H2hGroupsAddedDto> result = await ref
        .read(adminApiProvider)
        .addH2hGroups(groups: count);
    if (!mounted) return;
    setState(() => _busy = false);
    _snack(context, switch (result) {
      Ok<H2hGroupsAddedDto>(:final value) =>
        'أُضيفت المجموعات: ${value.groups.length} · المقاعد: ${value.seats} '
            '· بلا مقعد بعد: ${value.waiting}',
      Err<H2hGroupsAddedDto>(:final error) => h2hAdminErrorMessage(error),
    });
    _reload();
    ref.invalidate(adminH2hGroupsProvider(widget.day));
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<H2hControlsDto> controls = ref.watch(
      adminH2hControlsProvider(widget.day),
    );
    return ListView(
      key: const Key('admin.h2h.controls.list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: <Widget>[
        ...widget.header,
        ...controls.when<List<Widget>>(
          loading: _loading,
          error: (Object error, _) =>
              _failed(error, _reload, 'تعذّر تحميل الإعدادات'),
          data: (H2hControlsDto data) => _content(context, data),
        ),
      ],
    );
  }

  List<Widget> _content(BuildContext context, H2hControlsDto data) {
    final H2hSettingsDto s = data.settings;
    final bool auto = _auto ?? s.autoApprove;
    final int lead = _lead ?? s.leadHours;
    final int days = _days ?? s.minActiveDays;
    final bool changed =
        auto != s.autoApprove || lead != s.leadHours || days != s.minActiveDays;
    return <Widget>[
      AdminCard(
        key: const Key('admin.h2h.settings'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('الإعدادات', style: _heading(context)),
            const SizedBox(height: AppSpacing.sm),
            // s215 auto row: the sentence and its switch are one node.
            MergeSemantics(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'الاعتماد التلقائي للأيام التي فيها 6 مباريات أو أكثر',
                      style: context.text.bodyMedium?.copyWith(
                        color: context.tokens.textPrimary,
                      ),
                    ),
                  ),
                  Switch(
                    key: const Key('admin.h2h.settings.auto'),
                    value: auto,
                    onChanged: _busy
                        ? null
                        : (bool v) => setState(() => _auto = v),
                  ),
                ],
              ),
            ),
            _Stepper(
              keyPrefix: 'admin.h2h.settings.lead',
              label: 'يعتمد اليوم قبل أول مباراة بـ $lead ساعة',
              value: lead,
              min: s.leadHoursMin,
              max: s.leadHoursMax,
              enabled: !_busy,
              onChanged: (int v) => setState(() => _lead = v),
            ),
            _Stepper(
              keyPrefix: 'admin.h2h.settings.days',
              label: 'يدخل القرعة من توقّع في $days أيام من الشهر',
              value: days,
              min: s.minActiveDaysMin,
              max: s.minActiveDaysMax,
              enabled: !_busy,
              onChanged: (int v) => setState(() => _days = v),
            ),
            Text(
              'أيام النشاط تُطبَّق عند إغلاق الشهر وعند القرعة التالية.',
              style: _muted(context),
            ),
            if (s.updatedByName != null && s.updatedAt != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'آخر تعديل: ${s.updatedByName!.isEmpty ? 'مشرف' : s.updatedByName!} · '
                '${formatTimestamp(context, s.updatedAt!)}',
                key: const Key('admin.h2h.settings.updated'),
                style: _muted(context),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            AdminPrimaryButton(
              key: const Key('admin.h2h.settings.save'),
              label: 'حفظ الإعدادات',
              icon: Icons.save_rounded,
              loading: _busy,
              onPressed: changed && !_busy ? () => unawaited(_save(s)) : null,
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      AdminCard(
        key: const Key('admin.h2h.days'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('أيام الشهر', style: _heading(context)),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'اليوم المستبعد لا يعتمده الخادم وحده، ويبقى بإمكانك اعتماده '
              'يدوياً من «الجولات».',
              style: _muted(context),
            ),
            const SizedBox(height: AppSpacing.sm),
            if (data.days.isEmpty)
              Text(
                'لا أيام قادمة فيها مباريات في هذا الشهر',
                key: const Key('admin.h2h.days.empty'),
                style: _muted(context),
              ),
            for (final H2hControlDayDto d in data.days)
              Padding(
                key: Key('admin.h2h.day.${d.day}'),
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                // s215 day row: the day and its switch are one node.
                child: MergeSemantics(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${h2hDayLabel(d.day)} · ${d.fixtureCount} مباريات'
                          '${d.round != null ? ' · الجولة ${d.round}' : ''}'
                          '${d.excluded ? ' · مستبعد' : ''}',
                          style: context.text.bodyMedium?.copyWith(
                            color: context.tokens.textPrimary,
                          ),
                        ),
                      ),
                      if (d.round == null)
                        Switch(
                          key: Key('admin.h2h.day.${d.day}.auto'),
                          value: !d.excluded,
                          onChanged: _busy
                              ? null
                              : (_) => unawaited(_toggleDay(d)),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      AdminCard(
        key: const Key('admin.h2h.jobs'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('مهام الدوري', style: _heading(context)),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'تعمل وحدها كل خمس دقائق. شغّلها الآن بعد تعديل الإعدادات أو '
              'الأيام لترى أثرها فوراً.',
              style: _muted(context),
            ),
            const SizedBox(height: AppSpacing.sm),
            AdminSecondaryButton(
              key: const Key('admin.h2h.jobs.run'),
              label: 'تشغيل المهام الآن',
              icon: Icons.play_arrow_rounded,
              onPressed: _busy ? null : () => unawaited(_runJobs()),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      AdminCard(
        key: const Key('admin.h2h.extraGroups'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('مجموعات إضافية', style: _heading(context)),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'تُضاف إلى الشهر الجاري من اللاعبين الذين ليس لهم مقعد وتوقّعوا '
              'في ${s.minActiveDays} أيام منه على الأقل، الأكثر أياماً أولاً، '
              '${h2hUsesJanuaryRules(data.monthStart) ? '12' : '20'} لاعباً '
              'في كل مجموعة، بأرقام تتبع آخر مجموعة في الشهر. '
              'تلعب المجموعة الجديدة كل جولات الشهر بتوقعات أعضائها، '
              'ولا تدخل مجموعات الكأس.',
              style: _muted(context),
            ),
            _Stepper(
              keyPrefix: 'admin.h2h.extraGroups.count',
              label: 'عدد المجموعات: $_extraGroups',
              value: _extraGroups,
              min: 1,
              max: 10,
              enabled: !_busy,
              onChanged: (int v) => setState(() => _extraGroups = v),
            ),
            const SizedBox(height: AppSpacing.sm),
            AdminPrimaryButton(
              key: const Key('admin.h2h.extraGroups.add'),
              label: 'إضافة المجموعات',
              icon: Icons.group_add_rounded,
              loading: _busy,
              onPressed: _busy ? null : () => unawaited(_addGroups()),
            ),
          ],
        ),
      ),
    ];
  }
}

/// A whole number between [min] and [max] with − and + buttons.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.keyPrefix,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
  });

  final String keyPrefix;
  final String label;
  final int value;
  final int min;
  final int max;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            key: Key('$keyPrefix.label'),
            style: context.text.bodyMedium?.copyWith(
              color: context.tokens.textPrimary,
            ),
          ),
        ),
        IconButton(
          key: Key('$keyPrefix.dec'),
          tooltip: 'إنقاص $label',
          icon: const Icon(Icons.remove_rounded),
          onPressed: enabled && value > min ? () => onChanged(value - 1) : null,
        ),
        IconButton(
          key: Key('$keyPrefix.inc'),
          tooltip: 'زيادة $label',
          icon: const Icon(Icons.add_rounded),
          onPressed: enabled && value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
