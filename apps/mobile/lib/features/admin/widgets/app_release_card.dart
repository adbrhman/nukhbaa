/// بطاقة «إصدار التطبيق» في لوحة المشرف (الدفعة 147، الهجرة 0113): أحدث
/// إصدار منشور ورقمه، وأقدم إصدار ما زال مدعومًا، وزرّا رفعه إلى أحدث إصدار
/// أو إلغائه.
///
/// الحد الأدنى دائمًا إصدار منشور: لا يكتب المشرف رقمًا بيده، فلا يمكن أن
/// يُحبس أحد خلف إصدار غير موجود. من كانت نسخته أقدم منه يرى عند فتح
/// التطبيق شاشة «حدِّث نُخبة لتكمل» ولا يكمل قبل التحديث. النسخ المثبّتة قبل
/// هذه الدفعة لا تعرف الحد الأدنى: يصلها الإعلان فقط.
///
/// نسخة Google Play لها حدها الخاص (السكربت 253، الهجرة 0206): يكتب المشرف
/// رقم الإصدار (versionCode) بعد أن يتأكد أنه منشور في المتجر، لأن رقم أحدث
/// APK لا يكون رقم حزمة Play أبدًا. لا يمس أحد الحدين الآخر.
///
/// صف حدّ Play (رقمه وزره) لصاحب مقعد مالك وحده (sec10، القرار d8): من لا
/// مقعد له يرى حدّ APK فقط، وجلسة لم تُحمَّل أو فشلت تُعدّ بلا مقعد.
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
// NKadm03cb_20
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/error/error_presenter.dart';
import '../../../core/providers.dart';
// NKadm03cb_21
import '../../../core/ui/app_bottom_sheet.dart';
import '../../../core/ui/app_button.dart';
import '../../auth/session_controller.dart';
import '../screens/sections/hidden_accounts_section.dart'
    show isOwnerAdminSession;
import 'admin_confirm_sheet.dart';
import 'admin_ui_kit.dart';

/// أحدث إصدار والحد الأدنى كما يراهما اللاعبون (`GET /app/latest-build`).
/// القراءة الفاشلة تظهر فورًا بلا إعادة محاولة تلقائية.
final appReleaseProvider = FutureProvider.autoDispose<LatestBuildDto>((
  ref,
) async {
  final Result<LatestBuildDto> result = await ref
      .watch(appApiProvider)
      .latestBuild();
  return switch (result) {
    Ok<LatestBuildDto>(:final value) => value,
    Err<LatestBuildDto>(:final error) => throw error,
  };
}, retry: (_, _) => null);

/// البطاقة نفسها.
class AppReleaseCard extends ConsumerStatefulWidget {
  /// ينشئ البطاقة.
  const AppReleaseCard({super.key});

  @override
  ConsumerState<AppReleaseCard> createState() => _AppReleaseCardState();
}

class _AppReleaseCardState extends ConsumerState<AppReleaseCard> {
  bool _busy = false;
  AppError? _error;

  Future<void> _set({required bool toLatest, int? latest}) async {
    // NKadm03cb_22
    // Raising the floor locks players out, so it is held; lifting it is the
    // way out and is not. The server keeps no reason for this floor.
    final String? confirmed = await showAdminConfirmSheet(
      context,
      title: toLatest ? 'إجبار التحديث' : 'إلغاء الحد الأدنى',
      impact: toLatest
          ? 'كل من نسخته أقدم من الإصدار رقم $latest سيرى عند فتح التطبيق '
                'شاشة «يتوفر تحديث جديد» ويبدأ التنزيل وحده، ولن يكمل قبل '
                'التحديث. يصل هذا كل النسخ منذ 15 أكتوبر، ولا يصل ما قبلها. '
                'إلغاء الحد الأدنى يعيد الجميع إلى الوضع العادي.'
          : 'لا يُطلب من أحد أن يحدّث، ويعود من حُبس خلف الحد إلى التطبيق. '
                'لا يمس هذا حد نسخة Google Play.',
      confirmLabel: toLatest ? 'اجعله الحد الأدنى' : 'ألغِ الحد',
      destructive: toLatest,
      hold: toLatest,
    );
    if (confirmed == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final AdminApi api = ref.read(adminApiProvider);
    final Result<AppUpdatePolicyDto> result = await api.setMinSupportedBuild(
      toLatest: toLatest,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result case Err<AppUpdatePolicyDto>(:final error)) _error = error;
    });
    ref.invalidate(appReleaseProvider);
  }

  // NKadm03cb_23
  /// Asks for the Play minimum ([current] shown), then for the reason on the
  /// confirmation sheet, and stores it; an empty number clears it.
  /// Arabic-Indic digits are read as
  /// digits. The reason is required: the server keeps it with the figure
  /// it replaced and refuses a change without one (sec02).
  // NKSEC02E_04
  Future<void> _setPlay(int? current) async {
    // NKadm03cb_24
    final String? number = await AppBottomSheet.show<String>(
      context,
      builder: (_) => _PlayNumberSheet(current: current),
    );
    if (number == null || !mounted) return;
    final int? buildNumber = number.isEmpty
        ? null
        : int.tryParse(_westernDigits(number));
    if (number.isNotEmpty && (buildNumber == null || buildNumber < 1)) {
      setState(() => _error = _playNumberInvalid);
      return;
    }
    // Only a higher floor locks more players out, so only that is held.
    final bool raising =
        buildNumber != null && (current == null || buildNumber > current);
    final String? reason = await showAdminConfirmSheet(
      context,
      title: buildNumber == null
          ? 'إلغاء حد نسخة Play'
          : 'حد نسخة Play: رقم $buildNumber',
      impact: buildNumber == null
          ? 'لا يُطلب من أحد من مستخدمي نسخة المتجر أن يحدّث. لا يمس هذا '
                'نسخة APK. يُحفظ السبب مع القيمة السابقة واسمك.'
          : 'من كانت نسخته من المتجر أقدم من $buildNumber يرى شاشة التحديث، '
                'وزرها يفتح المتجر. تأكد أن الإصدار منشور في Google Play '
                'للجميع. لا يمس هذا نسخة APK. يُحفظ السبب مع القيمة السابقة '
                'واسمك.',
      confirmLabel: 'احفظ الحد',
      askReason: true,
      destructive: raising,
      hold: raising,
    );
    if (reason == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final AdminApi api = ref.read(adminApiProvider);
    final Result<PlayUpdatePolicyDto> result = await api
        .setMinSupportedPlayBuild(buildNumber, reason: reason);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result case Err<PlayUpdatePolicyDto>(:final error)) _error = error;
    });
    ref.invalidate(appReleaseProvider);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final AsyncValue<LatestBuildDto> release = ref.watch(appReleaseProvider);
    final TextStyle line = TextStyle(color: t.textPrimary);
    // NKSEC10B_01
    // The Play minimum is the owner's alone (d1, d8): its row is drawn for an
    // owner seat only; a session not loaded yet or failed counts as no seat.
    final bool owner = isOwnerAdminSession(
      ref.watch(sessionControllerProvider).value,
    );

    return AdminCard(
      key: const Key('admin.appRelease'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const AdminSectionHeader(
            title: 'إصدار التطبيق',
            subtitle:
                'رفع الحد الأدنى يجعله أحدث إصدار منشور. ارفعه بعد إصلاح مهم '
                'فقط؛ الإصدارات العادية لا تُجبر أحدًا.',
          ),
          ...switch (release) {
            AsyncData<LatestBuildDto>(:final value) => <Widget>[
              Text(
                value.buildNumber == null
                    ? 'أحدث إصدار: بلا رقم (نُشر قبل هذه الميزة)'
                    : 'أحدث إصدار: رقم ${value.buildNumber}',
                key: const Key('admin.appRelease.latest'),
                style: line,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                value.minSupportedBuild == null
                    ? 'لا حد أدنى: لا يُطلب من أحد أن يحدّث'
                    : 'الحد الأدنى: رقم ${value.minSupportedBuild}',
                key: const Key('admin.appRelease.minimum'),
                style: line,
              ),
              const SizedBox(height: AppSpacing.md),
              AdminPrimaryButton(
                key: const Key('admin.appRelease.raise'),
                // Short: the kit's button is one unwrapped row.
                label: 'ارفع الحد الأدنى',
                icon: Icons.system_update_rounded,
                loading: _busy,
                onPressed:
                    _busy ||
                        value.buildNumber == null ||
                        value.buildNumber == value.minSupportedBuild
                    ? null
                    : () => _set(toLatest: true, latest: value.buildNumber),
              ),
              if (value.minSupportedBuild != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                AdminSecondaryButton(
                  key: const Key('admin.appRelease.clear'),
                  label: 'إلغاء الحد الأدنى',
                  icon: Icons.lock_open_rounded,
                  onPressed: _busy ? null : () => _set(toLatest: false),
                ),
              ],
              if (owner) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                Text(
                  value.minSupportedPlayBuild == null
                      ? 'نسخة Google Play: لا حد أدنى'
                      : 'نسخة Google Play: الحد الأدنى رقم '
                            '${value.minSupportedPlayBuild}',
                  key: const Key('admin.appRelease.playMinimum'),
                  style: line,
                ),
                const SizedBox(height: AppSpacing.sm),
                AdminSecondaryButton(
                  key: const Key('admin.appRelease.playSet'),
                  label: 'حد نسخة Play',
                  icon: Icons.storefront_rounded,
                  onPressed: _busy
                      ? null
                      : () => _setPlay(value.minSupportedPlayBuild),
                ),
              ],
            ],
            AsyncError<LatestBuildDto>() => <Widget>[
              Text(
                'تعذّرت قراءة أحدث إصدار.',
                key: const Key('admin.appRelease.loadError'),
                style: TextStyle(color: t.textSecondary),
              ),
              const SizedBox(height: AppSpacing.sm),
              AdminSecondaryButton(
                label: 'إعادة المحاولة',
                icon: Icons.refresh_rounded,
                onPressed: () => ref.invalidate(appReleaseProvider),
              ),
            ],
            _ => const <Widget>[LinearProgressIndicator()],
          },
          if (_error case final AppError error) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            AdminErrorBanner(
              key: const Key('admin.appRelease.error'),
              message: ErrorPresenter.message(error),
              detail: 'تعذّر حفظ الحد الأدنى',
            ),
          ],
        ],
      ),
    );
  }
}

/// What a Play minimum that is not a whole number above zero reads.
const AppError _playNumberInvalid = AppError.validation(
  'app.play_build_invalid',
  'اكتب رقم إصدار Google Play صحيحًا أكبر من صفر، أو اتركه فارغًا لإلغاء '
      'الحد.',
);

/// [text] with Arabic-Indic and Persian digits as ASCII digits: the
/// owner's keyboard is Arabic.
String _westernDigits(String text) {
  final StringBuffer out = StringBuffer();
  for (final int unit in text.codeUnits) {
    if (unit >= 0x0660 && unit <= 0x0669) {
      out.writeCharCode(unit - 0x0660 + 0x30);
    } else if (unit >= 0x06F0 && unit <= 0x06F9) {
      out.writeCharCode(unit - 0x06F0 + 0x30);
    } else {
      out.writeCharCode(unit);
    }
  }
  return out.toString();
}

// NKadm03cb_25
/// The first step of a Play minimum change: the versionCode typed (empty to
/// clear), trimmed; null when dismissed. The reason and the confirmation
/// come after it, on the confirmation sheet.
class _PlayNumberSheet extends StatefulWidget {
  const _PlayNumberSheet({required this.current});

  final int? current;

  @override
  State<_PlayNumberSheet> createState() => _PlayNumberSheetState();
}

class _PlayNumberSheetState extends State<_PlayNumberSheet> {
  late final TextEditingController _input = TextEditingController(
    text: widget.current?.toString() ?? '',
  );

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    // Flexible and scrolling: large text with the keyboard up must not
    // overflow the sheet.
    return Flexible(
      child: SingleChildScrollView(
        key: const Key('admin.appRelease.playSheet'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'الحد الأدنى لنسخة Google Play',
              style: context.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: t.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'اكتب رقم الإصدار (versionCode) المنشور في Google Play. اتركه '
              'فارغًا لإلغاء الحد.',
              style: context.text.bodyMedium?.copyWith(color: t.textSecondary),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              key: const Key('admin.appRelease.playInput'),
              controller: _input,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(hintText: 'مثل 845'),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppButton(
              key: const Key('admin.appRelease.playNext'),
              label: 'متابعة',
              size: AppButtonSize.medium,
              onPressed: () => Navigator.of(context).pop(_input.text.trim()),
            ),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              key: const Key('admin.appRelease.playCancel'),
              label: 'إلغاء',
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.medium,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
