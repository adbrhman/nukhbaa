// NK421_01
/// لوحة المالك لتتويج بطل الأسبوع (الخطة 13، السكربت 421): يختار المالك
/// الأسبوع من آخر الأسابيع، فيرى حالته (مباريات بلا نتيجة وما ينتظر إعادة
/// الاحتساب) ولوحته النهائية كما حسبها الخادم، ويختار لاعباً واحداً من
/// المتعادلين على الصدارة وحدهم، ويكتب سبباً إلزامياً، ويعاين الاحتفال بمكوّن
/// `WeekChampionSpotlight` نفسه، ثم يتوّج. وتُرفع الصورة بعد التتويج.
///
/// على نمط `champion_admin_section.dart` لبطل الشهر، وتختلف عنه في ثلاثة:
/// يُتوَّج لاعب واحد (كما يُنصِّب `OwnerWeekCrownDto` بطلاً واحداً)، والسبب
/// إلزامي من 1 إلى 500 حرف، والتتويج اليدوي لا يثبّت المنصة (المجدول وحده).
/// والأسبوع المتوَّج نهائي: تتغير فيه صورة البطل والمنصة وحدهما.
///
/// الخادم وحده يقرر من يحق له التتويج (`week.not_over` و`week.already_crowned`
/// و`week.not_first`)، وهذا القسم لا يرتّب ولا يحسب. ومساراته للمالك وحده
/// (`/owner/weeks`)، فلا يُرسل التطبيق شيئاً لغيره (انظر `AdminChampionsSection`).
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../../core/design/app_radius.dart';
import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/format/arabic_count.dart';
import '../../../../core/providers.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/user_avatar.dart';
import '../../../leaderboards/week_champions_providers.dart';
import '../../../leaderboards/week_keys.dart';
import '../../../leaderboards/widgets/week_champion_spotlight.dart';
import '../../widgets/admin_ui_kit.dart';
import 'champion_admin_section.dart'
    show
        ChampionPhoto,
        ChampionPhotoPicker,
        championPhotoMaxBytes,
        pickChampionPhotoFromGallery;

/// The longest reason the server takes (`week.reason_too_long`).
const int weekCrownReasonMaxLength = 500;

/// `GET /owner/weeks` -- the latest weeks, the current one first.
final adminOwnerWeeksProvider = FutureProvider.autoDispose<OwnerWeeksDto>((
  ref,
) async {
  return switch (await ref.watch(adminApiProvider).ownerWeeks()) {
    Ok<OwnerWeeksDto>(:final value) => value,
    Err<OwnerWeeksDto>(:final error) => throw error,
  };
});

/// `GET /owner/weeks/{week}` -- one week as the owner reads it before he
/// crowns it: its state, its board and its champion.
final adminOwnerWeekProvider = FutureProvider.autoDispose
    .family<OwnerWeekDetailDto, String>((ref, week) async {
      return switch (await ref.watch(adminApiProvider).ownerWeek(week)) {
        Ok<OwnerWeekDetailDto>(:final value) => value,
        Err<OwnerWeekDetailDto>(:final error) => throw error,
      };
    });

/// The week-champion tab of the owner's «الترتيب والأبطال».
class WeekChampionAdminSection extends ConsumerStatefulWidget {
  /// Creates the section; [pickPhoto] replaces the gallery (tests).
  const WeekChampionAdminSection({this.pickPhoto, super.key});

  /// Opens the gallery; null uses the device's picker.
  final ChampionPhotoPicker? pickPhoto;

  @override
  ConsumerState<WeekChampionAdminSection> createState() =>
      _WeekChampionAdminSectionState();
}

class _WeekChampionAdminSectionState
    extends ConsumerState<WeekChampionAdminSection> {
  final TextEditingController _reason = TextEditingController();
  String? _week;
  String? _chosen;
  ChampionPhoto? _photo;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reason.addListener(_onReason);
  }

  @override
  void dispose() {
    _reason
      ..removeListener(_onReason)
      ..dispose();
    super.dispose();
  }

  void _onReason() {
    if (mounted) setState(() {});
  }

  void _snack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _selectWeek(String week) {
    setState(() {
      _week = week;
      _chosen = null;
      _photo = null;
      _reason.clear();
    });
  }

  /// A change reaches the list, the week and the players' own screens.
  void _refresh(String week) {
    ref.invalidate(adminOwnerWeeksProvider);
    ref.invalidate(adminOwnerWeekProvider(week));
    ref.invalidate(weekChampionsProvider);
  }

  /// Picks a picture, checks it, and answers it; null (with a message) when
  /// it cannot be used.
  Future<ChampionPhoto?> _pick() async {
    final ChampionPhoto? photo;
    try {
      photo = await (widget.pickPhoto ?? pickChampionPhotoFromGallery)();
    } on Object {
      if (mounted) _snack('تعذّر فتح الصورة');
      return null;
    }
    if (photo == null || !mounted) return null;
    if (photo.bytes.length > championPhotoMaxBytes) {
      _snack('الصورة أكبر من 512 ك.ب، اختر صورة أصغر');
      return null;
    }
    return photo;
  }

  Future<void> _pickForChosen() async {
    final ChampionPhoto? photo = await _pick();
    if (photo == null || !mounted) return;
    setState(() => _photo = photo);
  }

  Future<bool> _upload(String week, String userId, ChampionPhoto p) async {
    final Result<OwnerWeekDetailDto> result = await ref
        .read(adminApiProvider)
        .setOwnerWeekPhoto(
          week: week,
          userId: userId,
          bytes: p.bytes,
          contentType: p.mime,
        );
    return result is Ok<OwnerWeekDetailDto>;
  }

  /// Sets or replaces the picture of the champion or of a podium place of a
  /// week already crowned.
  Future<void> _replacePhoto(String week, String userId) async {
    final ChampionPhoto? photo = await _pick();
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    final bool ok = await _upload(week, userId, photo);
    if (!mounted) return;
    setState(() => _busy = false);
    _refresh(week);
    _snack(ok ? 'تم حفظ الصورة' : 'تعذّر رفع الصورة، أعد المحاولة');
  }

  bool get _reasonValid {
    final int length = _reason.text.trim().length;
    return length >= 1 && length <= weekCrownReasonMaxLength;
  }

  Future<void> _crown(OwnerWeekDetailDto data) async {
    final String? chosenId = _chosen;
    if (chosenId == null || !_reasonValid) return;
    OwnerWeekBoardLineDto? line;
    for (final OwnerWeekBoardLineDto l in data.board) {
      if (l.userId == chosenId) {
        line = l;
        break;
      }
    }
    if (line == null) return;
    final String why = _reason.text.trim();
    final String range = WeekKeys.rangeLabel(
      data.week,
      Localizations.localeOf(context).toString(),
    );
    final bool unfinished = data.state.waiting > 0 || data.state.rescore > 0;
    final bool? confirmed = await AppDialog.confirm(
      context,
      title: 'تتويج أسبوع $range',
      message:
          'سيُتوَّج: ${line.displayName}.\n'
          'السبب: $why\n'
          'يظهر الاحتفال في تبويب «الأسبوع» ما دامت مدته جارية '
          '(24 ساعة بعد انتهاء الأسبوع)، ويبقى البطل في سجل أبطال '
          'الأسابيع. التتويج نهائي: لا يُلغى ولا يُستبدل.'
          '${unfinished ? '\nتنبيه: الأسبوع فيه مباريات بلا نتيجة أو نقاط لم تكتمل بعد.' : ''}',
      confirmLabel: 'تتويج',
      cancelLabel: 'إلغاء',
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    final Result<OwnerWeekDetailDto> crowned = await ref
        .read(adminApiProvider)
        .crownOwnerWeek(week: data.week, userId: chosenId, reason: why);
    if (!mounted) return;
    if (crowned is Err<OwnerWeekDetailDto>) {
      setState(() => _busy = false);
      _snack(ErrorPresenter.message(crowned.error));
      // The week may have changed under the owner (crowned by the server).
      _refresh(data.week);
      return;
    }

    // The crowning stands whatever happens to a picture; one that did not go
    // up is added again from the crowned week's card.
    bool photoOk = true;
    final ChampionPhoto? photo = _photo;
    if (photo != null) {
      photoOk = await _upload(data.week, chosenId, photo);
      if (!mounted) return;
    }
    setState(() {
      _busy = false;
      _chosen = null;
      _photo = null;
      _reason.clear();
    });
    _refresh(data.week);
    _snack(
      photoOk
          ? 'تم التتويج، والاحتفال ظاهر الآن في تبويب «الأسبوع»'
          : 'تم التتويج، وتعذّر رفع الصورة: أضفها من «تغيير الصورة»',
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? week = _week;
    return ListView(
      key: const Key('admin.weekChampion.list'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: <Widget>[
        const AdminSectionHeader(
          title: 'تتويج بطل الأسبوع',
          subtitle:
              'اختر الأسبوع، راجع لوحته النهائية، اختر بطلاً من المتعادلين '
              'على الصدارة واكتب السبب، وعاين الاحتفال قبل التتويج.',
        ),
        ref
            .watch(adminOwnerWeeksProvider)
            .when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (Object error, _) => Column(
                children: <Widget>[
                  AdminErrorBanner(
                    key: const Key('admin.weekChampion.weeksError'),
                    message: error is AppError
                        ? ErrorPresenter.message(error)
                        : 'تعذّر تحميل الأسابيع',
                  ),
                  TextButton(
                    key: const Key('admin.weekChampion.weeksRetry'),
                    onPressed: () => ref.invalidate(adminOwnerWeeksProvider),
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
              data: (OwnerWeeksDto data) => _weeks(context, data),
            ),
        if (week != null) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          ref
              .watch(adminOwnerWeekProvider(week))
              .when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(AppSpacing.xl),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (Object error, _) => Column(
                  children: <Widget>[
                    AdminErrorBanner(
                      key: const Key('admin.weekChampion.error'),
                      message: error is AppError
                          ? ErrorPresenter.message(error)
                          : 'تعذّر تحميل ترتيب الأسبوع',
                    ),
                    TextButton(
                      key: const Key('admin.weekChampion.retry'),
                      onPressed: () =>
                          ref.invalidate(adminOwnerWeekProvider(week)),
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
                data: (OwnerWeekDetailDto data) => data.champion == null
                    ? _toCrown(context, data)
                    : _crowned(context, data),
              ),
        ],
      ],
    );
  }

  /// The latest weeks, one tap to choose.
  Widget _weeks(BuildContext context, OwnerWeeksDto data) {
    if (data.weeks.isEmpty) {
      return const AdminEmptyState(
        key: Key('admin.weekChampion.empty'),
        icon: Icons.emoji_events_outlined,
        title: 'لا أسابيع بعد',
      );
    }
    final String locale = Localizations.localeOf(context).toString();
    return AdminCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: <Widget>[
            for (final OwnerWeekSummaryDto w in data.weeks)
              _WeekRow(
                summary: w,
                range: WeekKeys.rangeLabel(w.week, locale),
                selected: w.week == _week,
                onTap: _busy ? null : () => _selectWeek(w.week),
              ),
          ],
        ),
      ),
    );
  }

  /// A week with no champion: its state, the top of its board, the chosen
  /// player, the reason, the preview and the crowning button.
  Widget _toCrown(BuildContext context, OwnerWeekDetailDto data) {
    final AppTokens t = context.tokens;
    final OwnerWeekStateDto state = data.state;
    final String? chosenId = _chosen;
    OwnerWeekBoardLineDto? chosenLine;
    for (final OwnerWeekBoardLineDto l in data.board) {
      if (l.userId == chosenId) chosenLine = l;
    }
    final bool canCrown =
        data.isOver && chosenLine != null && _reasonValid && !_busy;
    final int reasonLength = _reason.text.trim().length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!data.isOver)
          const AdminErrorBanner(
            key: Key('admin.weekChampion.notOver'),
            message: 'الأسبوع لم ينتهِ بعد، ولا يُتوَّج قبل انتهائه.',
          ),
        if (state.waiting > 0) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          AdminErrorBanner(
            key: const Key('admin.weekChampion.waiting'),
            message:
                '${arabicCount(state.waiting, ArabicNoun.matches)} '
                'بلا نتيجة بعد. التتويج الآن يعتمد الترتيب الحالي.',
            detail: state.waitingNames,
          ),
        ],
        if (state.rescore > 0) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          AdminErrorBanner(
            key: const Key('admin.weekChampion.rescore'),
            message:
                'نقاط ${arabicCount(state.rescore, ArabicNoun.matches)} '
                'لم تكتمل بعد، وقد يتغيّر الترتيب.',
          ),
        ],
        if (state.skipped > 0) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${arabicCount(state.skipped, ArabicNoun.matches)} '
            'مؤجلة أو ملغاة لا تُحسب.',
            key: const Key('admin.weekChampion.skipped'),
            style: context.text.bodySmall?.copyWith(color: t.textSecondary),
          ),
        ],
        if (data.board.isEmpty)
          const AdminEmptyState(
            key: Key('admin.weekChampion.noBoard'),
            icon: Icons.emoji_events_outlined,
            title: 'لا ترتيب لهذا الأسبوع بعد',
          ),
        if (data.board.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            data.leaderCount > 1
                ? 'تعادل ${data.leaderCount} على الصدارة: اختر واحداً منهم.'
                : 'الترتيب النهائي: يُتوَّج صاحب المركز الأول.',
            key: const Key('admin.weekChampion.hint'),
            style: context.text.bodySmall?.copyWith(color: t.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          AdminCard(
            padding: EdgeInsets.zero,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: <Widget>[
                  for (int i = 0; i < data.board.length; i++)
                    _CandidateRow(
                      line: data.board[i],
                      chosen: data.board[i].userId == chosenId,
                      canChoose: data.isOver && i < data.leaderCount && !_busy,
                      onChosen: (bool on) => setState(() {
                        _chosen = on ? data.board[i].userId : null;
                        _photo = null;
                      }),
                    ),
                ],
              ),
            ),
          ),
        ],
        if (chosenLine != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: Key('admin.weekChampion.photo.${chosenLine.userId}'),
              onPressed: _busy ? null : () => unawaited(_pickForChosen()),
              icon: Icon(
                _photo != null
                    ? Icons.check_circle_rounded
                    : Icons.add_photo_alternate_outlined,
                color: _photo != null ? t.success : null,
              ),
              label: Text(_photo != null ? 'تغيير الصورة' : 'إضافة صورة البطل'),
            ),
          ),
          if (_photo != null)
            Text(
              'تُرفع الصورة بعد التتويج، ولا تظهر في المعاينة أدناه.',
              key: const Key('admin.weekChampion.photoNote'),
              style: context.text.labelSmall?.copyWith(color: t.textSecondary),
            ),
          const SizedBox(height: AppSpacing.md),
          AdminTextField(
            key: const Key('admin.weekChampion.reason'),
            controller: _reason,
            hint: 'سبب التتويج (إلزامي، حتى 500 حرف)',
            enabled: !_busy,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$reasonLength / $weekCrownReasonMaxLength',
            key: const Key('admin.weekChampion.reasonCount'),
            style: context.text.labelSmall?.copyWith(
              color: reasonLength > weekCrownReasonMaxLength
                  ? t.errorText
                  : t.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'المعاينة: هكذا يظهر أعلى تبويب «الأسبوع»',
            style: context.text.titleSmall?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _Preview(
            champion: WeekChampionDto(
              week: data.week,
              userId: chosenLine.userId,
              displayName: chosenLine.displayName,
              points: chosenLine.points,
              exactCount: chosenLine.exactCount,
              decidedCount: chosenLine.decidedCount,
              crownedAt: '',
              celebrateUntil: '',
              avatarUrl: chosenLine.avatarUrl,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        AdminPrimaryButton(
          key: const Key('admin.weekChampion.crown'),
          label: 'تتويج البطل',
          icon: Icons.emoji_events_rounded,
          loading: _busy,
          onPressed: canCrown ? () => unawaited(_crown(data)) : null,
        ),
        const SizedBox(height: AppSpacing.lg),
        _autoCrown(context),
      ],
    );
  }

  /// The automatic crowning: what the server does by itself.
  Widget _autoCrown(BuildContext context) {
    final AppTokens t = context.tokens;
    return AdminCard(
      key: const Key('admin.weekChampion.auto'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'التتويج التلقائي',
            style: context.text.titleSmall?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'يُتوَّج الأسبوع وحده بعد آخر مباراة فيه بخمس دقائق، وبعد '
            'احتساب كل النقاط، ما دام مفتاح «تتويج الأسبوع» يعمل. المباراة '
            'المؤجلة أو الملغاة لا تُحسب. وإن تعادل المتصدرون بعد كل '
            'الكواسر تصلك رسالة لتختار هنا بنفسك. التتويج اليدوي لا يثبّت '
            'المنصة: يثبّتها المجدول وحده.',
            style: context.text.bodySmall?.copyWith(color: t.textSecondary),
          ),
        ],
      ),
    );
  }

  /// A crowned week: its champion and who crowned, the pictures to change,
  /// and the celebration as the players see it.
  Widget _crowned(BuildContext context, OwnerWeekDetailDto data) {
    final AppTokens t = context.tokens;
    final OwnerWeekChampionDto champion = data.champion!;
    final String by = champion.source == 'owner'
        ? 'توّجه المالك${champion.reason == null ? '' : ': ${champion.reason}'}'
        : 'توّجه الخادم تلقائياً';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const AdminSuccessBanner(
          key: Key('admin.weekChampion.crownedBanner'),
          message: 'هذا الأسبوع متوَّج.',
        ),
        const SizedBox(height: AppSpacing.md),
        AdminListRow(
          key: Key('admin.weekChampion.crowned.${champion.userId}'),
          leadingIcon: Icons.emoji_events_rounded,
          leadingColor: t.gold,
          title: champion.displayName,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            by,
            key: const Key('admin.weekChampion.crownedBy'),
            style: context.text.bodySmall?.copyWith(color: t.textSecondary),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // The picture button sits under the name, not beside it: an outlined
        // button has an unbounded minimum width the app's theme gives it,
        // which a row cannot lay out.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: AdminSecondaryButton(
            key: Key('admin.weekChampion.replacePhoto.${champion.userId}'),
            label: champion.photoUrl == null
                ? 'إضافة صورة البطل'
                : 'تغيير الصورة',
            semanticsLabel:
                '${champion.photoUrl == null ? 'إضافة صورة البطل' : 'تغيير الصورة'}: '
                '${champion.displayName}',
            icon: Icons.add_photo_alternate_outlined,
            onPressed: _busy
                ? null
                : () => unawaited(_replacePhoto(data.week, champion.userId)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final OwnerWeekPodiumDto p in data.podium) ...<Widget>[
          AdminListRow(
            key: Key('admin.weekChampion.podium.${p.place}'),
            leadingIcon: Icons.military_tech_rounded,
            leadingColor: t.textSecondary,
            title:
                'المركز ${p.place == 2 ? 'الثاني' : 'الثالث'}: ${p.displayName}',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: AdminSecondaryButton(
              key: Key('admin.weekChampion.podium.${p.place}.photo'),
              label: p.photoUrl == null ? 'إضافة صورة' : 'تغيير الصورة',
              semanticsLabel:
                  '${p.photoUrl == null ? 'إضافة صورة' : 'تغيير الصورة'}: '
                  '${p.displayName}',
              icon: Icons.add_photo_alternate_outlined,
              onPressed: _busy
                  ? null
                  : () => unawaited(_replacePhoto(data.week, p.userId)),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        const SizedBox(height: AppSpacing.md),
        _Preview(
          champion: WeekChampionDto(
            week: data.week,
            userId: champion.userId,
            displayName: champion.displayName,
            points: champion.points,
            exactCount: champion.exactCount,
            decidedCount: champion.decidedCount,
            crownedAt: champion.crownedAt,
            celebrateUntil: '',
            photoUrl: champion.photoUrl,
            avatarUrl: champion.avatarUrl,
          ),
          podium: <WeekPodiumDto>[
            for (final OwnerWeekPodiumDto p in data.podium)
              WeekPodiumDto(
                week: data.week,
                place: p.place,
                userId: p.userId,
                displayName: p.displayName,
                points: p.points,
                exactCount: p.exactCount,
                decidedCount: p.decidedCount,
                photoUrl: p.photoUrl,
                avatarUrl: p.avatarUrl,
              ),
          ],
        ),
      ],
    );
  }
}

/// One week of the list: its range, where it stands, and a tap to choose it.
class _WeekRow extends StatelessWidget {
  const _WeekRow({
    required this.summary,
    required this.range,
    required this.selected,
    required this.onTap,
  });

  final OwnerWeekSummaryDto summary;
  final String range;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final OwnerWeekChampionDto? champion = summary.champion;
    final String status = champion != null
        ? 'متوَّج: ${champion.displayName}'
        : summary.isOver
        ? 'انتهى ولم يُتوَّج'
        : 'جارٍ';
    return InkWell(
      key: Key('admin.weekChampion.week.${summary.week}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              champion != null
                  ? Icons.emoji_events_rounded
                  : Icons.event_outlined,
              color: champion != null ? t.gold : t.textSecondary,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    range,
                    style: context.text.bodyMedium?.copyWith(
                      color: t.textPrimary,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  Text(
                    status,
                    style: context.text.labelSmall?.copyWith(
                      color: t.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(
                Icons.check_circle_rounded,
                key: Key('admin.weekChampion.selected.${summary.week}'),
                color: t.success,
              ),
          ],
        ),
      ),
    );
  }
}

/// One line of the week's board; only a leader can be chosen.
class _CandidateRow extends StatelessWidget {
  const _CandidateRow({
    required this.line,
    required this.chosen,
    required this.canChoose,
    required this.onChosen,
  });

  final OwnerWeekBoardLineDto line;
  final bool chosen;
  final bool canChoose;
  final ValueChanged<bool> onChosen;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final OwnerWeekBoardLineDto c = line;
    final String accuracy = c.decidedCount <= 0
        ? '—'
        : '${(c.exactCount * 100 / c.decidedCount).round()}%';
    return Padding(
      key: Key('admin.weekChampion.candidate.${c.userId}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        children: <Widget>[
          Checkbox(
            key: Key('admin.weekChampion.choose.${c.userId}'),
            semanticLabel: c.displayName,
            value: chosen,
            onChanged: canChoose ? (bool? v) => onChosen(v ?? false) : null,
          ),
          Text(
            '${c.rank}',
            style: context.text.labelLarge?.copyWith(
              color: c.rank == 1 ? t.gold : t.textMuted,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          UserAvatar(
            displayName: c.displayName,
            avatarUrl: c.avatarUrl,
            size: 32,
            gradient: false,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  c.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${arabicCount(c.points, ArabicNoun.points)} · '
                  'دقة \u200E$accuracy',
                  style: context.text.labelSmall?.copyWith(
                    color: t.textSecondary,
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

/// The week tab's celebration as the players will see it: the real
/// [WeekChampionSpotlight], with the podium when there is one.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.champion,
    this.podium = const <WeekPodiumDto>[],
  });

  final WeekChampionDto champion;
  final List<WeekPodiumDto> podium;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    return Container(
      key: const Key('admin.weekChampion.preview'),
      decoration: BoxDecoration(
        color: t.background,
        borderRadius: AppRadius.brLg,
        border: Border.all(color: t.border),
      ),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: WeekChampionSpotlight(
        champion: champion,
        podium: podium,
        keyPrefix: 'admin.weekChampion.spotlight',
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),
    );
  }
}
