/// ورقة النتيجة (adm04b): الفريقان وعدّادا الأهداف وزر مثبت يعرض النتيجة.
/// الزر يسجّل النتيجة ثم يحتسبها ثم يرحّل نقاطها، بالترتيب نفسه في «تسجيل
/// النتائج»، ورفض السيرفر يظهر داخل الورقة.
library;

// NKadm04b_01
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/error/error_presenter.dart';
import '../../../core/ui/app_bottom_sheet.dart';
import '../../../core/ui/app_button.dart';
import '../../../l10n/app_localizations.dart';
import '../admin_providers.dart';
import 'admin_ui_kit.dart';

/// Opens the sheet for [item]; the line to say when the result went through,
/// or null when the sheet was closed before that.
Future<String?> showAdminResultSheet(
  BuildContext context,
  CurrentMonthFixtureItemDto item,
) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // A drag would drop the run between two of its steps.
    enableDrag: false,
    constraints: const BoxConstraints(maxWidth: AppBottomSheet.contentMax),
    builder: (_) => _ResultSheet(item: item),
  );
}

class _ResultSheet extends ConsumerStatefulWidget {
  const _ResultSheet({required this.item});

  final CurrentMonthFixtureItemDto item;

  @override
  ConsumerState<_ResultSheet> createState() => _ResultSheetState();
}

class _ResultSheetState extends ConsumerState<_ResultSheet> {
  /// Null until the admin picks: 0-0 is never approved by one stray tap.
  int? _home;
  int? _away;
  bool _settling = false;

  /// The result is saved: the score is fixed while the rest is finished.
  bool _recorded = false;
  String? _stage;
  Object? _error;
  String? _resume;

  String get _homeName => widget.item.fixture.homeTeam ?? 'غير محدد';
  String get _awayName => widget.item.fixture.awayTeam ?? 'غير محدد';

  void _stageIs(String stage) {
    if (mounted) setState(() => _stage = stage);
  }

  void _stopped(AsyncValue<Object?>? state, [String? step]) {
    setState(() {
      _error = state?.error;
      _resume = step == null
          ? null
          : 'النتيجة محفوظة، وتوقّف الاعتماد عند «$step». اضغط الزر مرة أخرى '
                'ليكمل، أو أكمله من «تسجيل النتائج»: ما تمّ لا يتكرر.';
    });
  }

  Future<bool> _run(int home, int away) async {
    final String fixtureId = widget.item.fixture.fixtureId;
    final String seasonId = widget.item.fixture.seasonId;
    _stageIs('جارٍ تسجيل النتيجة…');
    await ref
        .read(recordFixtureResultControllerProvider.notifier)
        .record(
          fixtureId: fixtureId,
          seasonId: seasonId,
          homeGoals: home,
          awayGoals: away,
        );
    if (!mounted) return false;
    final recorded = ref.read(recordFixtureResultControllerProvider);
    if (recorded is! AsyncData<FixtureResultDto>) {
      _stopped(recorded, _recorded ? 'تسجيل النتيجة' : null);
      return false;
    }
    setState(() => _recorded = true);
    _stageIs('جارٍ احتساب نقاط التوقعات…');
    await ref
        .read(scoreFixtureControllerProvider.notifier)
        .score(fixtureId, seasonId);
    if (!mounted) return false;
    final scored = ref.read(scoreFixtureControllerProvider);
    if (scored is! AsyncData<FixtureScoresDto>) {
      _stopped(scored, 'احتساب النقاط');
      return false;
    }
    _stageIs('جارٍ الترحيل إلى سجل النقاط…');
    await ref
        .read(postFixtureToLedgerControllerProvider.notifier)
        .post(fixtureId, seasonId);
    if (!mounted) return false;
    final posted = ref.read(postFixtureToLedgerControllerProvider);
    if (posted is! AsyncData<PostFixtureToLedgerResponseDto>) {
      _stopped(posted, 'الترحيل إلى السجل');
      return false;
    }
    return true;
  }

  Future<void> _settle() async {
    final int? home = _home;
    final int? away = _away;
    if (_settling || home == null || away == null) return;
    setState(() {
      _settling = true;
      _error = null;
      _resume = null;
    });
    bool done = false;
    try {
      done = await _run(home, away);
    } finally {
      if (mounted) {
        setState(() {
          _settling = false;
          _stage = null;
        });
      }
    }
    if (done && mounted) {
      Navigator.of(
        context,
      ).pop('اعتُمدت النتيجة: $_homeName $home، $_awayName $away');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Watched so the three commands live as long as the sheet does.
    ref.watch(recordFixtureResultControllerProvider);
    ref.watch(scoreFixtureControllerProvider);
    ref.watch(postFixtureToLedgerControllerProvider);
    final AppTokens t = context.tokens;
    final int? home = _home;
    final int? away = _away;
    final bool picked = home != null && away != null;
    final bool locked = _settling || _recorded;
    final TextStyle? quiet = context.text.bodySmall?.copyWith(
      color: t.textSecondary,
    );
    return PopScope<Object?>(
      canPop: !_settling,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'نتيجة المباراة',
                    style: context.text.titleMedium?.copyWith(
                      color: t.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('admin.resultSheet.close'),
                  tooltip: 'إغلاق',
                  onPressed: _settling
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: _Goals(
                            side: 'home',
                            team: _homeName,
                            value: home,
                            onChanged: locked
                                ? null
                                : (int v) => setState(() => _home = v),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _Goals(
                            side: 'away',
                            team: _awayName,
                            value: away,
                            onChanged: locked
                                ? null
                                : (int v) => setState(() => _away = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      AppLocalizations.of(context).adminResultRuleHint,
                      style: quiet,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'تُسجَّل النتيجة وتُحسب نقاط التوقعات وتُرحَّل. ما رُحّل '
                      'لا يتكرر، فتأكد قبل الاعتماد.',
                      style: quiet,
                    ),
                    if (picked) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      // The teams by name: no doubt which number is whose.
                      Text(
                        '$_homeName $home، $_awayName $away',
                        key: const Key('admin.resultSheet.summary'),
                        textAlign: TextAlign.center,
                        style: context.text.bodyMedium?.copyWith(
                          color: t.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      AdminErrorBanner(
                        message: ErrorPresenter.messageOf(_error!),
                      ),
                    ],
                    if (_resume != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        _resume!,
                        key: const Key('admin.resultSheet.resume'),
                        style: quiet,
                      ),
                    ],
                    if (_stage != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      Text(_stage!, textAlign: TextAlign.center, style: quiet),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              key: const Key('admin.resultSheet.confirm'),
              label: picked ? 'اعتمد $home-$away' : 'حدّد أهداف الفريقين',
              loading: _settling,
              onPressed: picked && !_settling ? _settle : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// One team's goals: its name, then more, the number and fewer, one above
/// the other so large text never pushes them off a narrow phone.
class _Goals extends StatelessWidget {
  const _Goals({
    required this.side,
    required this.team,
    required this.value,
    required this.onChanged,
  });

  final String side;
  final String team;
  final int? value;

  /// Null while the score is fixed.
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final ValueChanged<int>? change = onChanged;
    final int? goals = value;
    return Column(
      children: <Widget>[
        Text(
          team,
          textAlign: TextAlign.center,
          style: context.text.titleSmall?.copyWith(color: t.textPrimary),
        ),
        const SizedBox(height: AppSpacing.sm),
        IconButton.filledTonal(
          key: Key('admin.resultSheet.$side.plus'),
          tooltip: 'زد أهداف $team',
          onPressed: change == null
              ? null
              : () => change(goals == null ? 0 : goals + 1),
          icon: const Icon(Icons.add_rounded),
        ),
        Text(
          goals == null ? '–' : '$goals',
          key: Key('admin.resultSheet.$side.value'),
          style: context.text.displaySmall?.copyWith(
            color: t.textPrimary,
            fontWeight: FontWeight.w700,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        IconButton.filledTonal(
          key: Key('admin.resultSheet.$side.minus'),
          tooltip: 'أنقص أهداف $team',
          onPressed: change == null || goals == 0
              ? null
              : () => change(goals == null ? 0 : goals - 1),
          icon: const Icon(Icons.remove_rounded),
        ),
      ],
    );
  }
}
