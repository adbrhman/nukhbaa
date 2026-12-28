/// تبويب «المفاتيح» في «الإدارة العامة للمالك» (السكربت 289، البند 3 من
/// تقرير المالك، فوق الهجرة 0218): مفاتيح الطوارئ بيد المالكَين وحدهما،
/// أولها «تتويج الشهر» (القرار ق٠٤) الذي كان يُدار من محرر SQL.
///
/// كل مفتاح يظهر بحالته وآخر تغيير له: متى، ومن غيّره (أنت، أو المالك
/// الآخر، أو محرر SQL)، ولماذا. ولا يتغير مفتاح إلا بسبب مكتوب. يقرأ الخادم
/// المفتاح في كل دورة، فلا يحتاج التغيير إعادة نشر، ويُسجَّل الطلب في سجل
/// المالك. والخادم يجيب غير المالكَين بمسار غير موجود.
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
import '../../../../core/format/timestamps.dart';
import '../../../../core/providers.dart';
import '../../../../core/ui/app_badge.dart';
import '../../../../core/ui/app_button.dart';
import '../../widgets/admin_confirm_sheet.dart';
import '../../widgets/admin_ui_kit.dart';
import '../../widgets/app_release_card.dart';

// NK289_10
/// `GET /owner/switches`.
final ownerSwitchesProvider = FutureProvider.autoDispose<OwnerSwitchesDto>((
  ref,
) async {
  return switch (await ref.watch(adminApiProvider).ownerSwitches()) {
    Ok<OwnerSwitchesDto>(:final value) => value,
    Err<OwnerSwitchesDto>(:final error) => throw error,
  };
});

/// The longest reason the server keeps.
const int ownerSwitchReasonMaxLength = 200;

// NKadm03a_01
/// The parts of this page that the owners' center opens one at a time.
enum OwnerSwitchesPart { mode, play, h2h, rooms, release }

const Set<String> _h2hSwitchKeys = <String>{
  'chat',
  'h2h_rounds',
  'h2h_cup',
  'h2h_cup_crowning',
  'group_duels',
};

/// The part a switch belongs to. A key the app does not know yet goes to
/// [OwnerSwitchesPart.play], so no switch is ever out of reach.
OwnerSwitchesPart ownerSwitchPartOf(String key) {
  if (key == 'friend_duels') return OwnerSwitchesPart.rooms;
  if (_h2hSwitchKeys.contains(key)) return OwnerSwitchesPart.h2h;
  return OwnerSwitchesPart.play;
}

// NKadm03ca_02
/// Turning this one off stops every player: it is drawn first, in a red line,
/// and held rather than tapped.
bool _isCriticalSwitch(String key) => key == 'predictions';

List<OwnerSwitchDto> _criticalFirst(List<OwnerSwitchDto> lines) =>
    <OwnerSwitchDto>[
      for (final OwnerSwitchDto line in lines)
        if (_isCriticalSwitch(line.key)) line,
      for (final OwnerSwitchDto line in lines)
        if (!_isCriticalSwitch(line.key)) line,
    ];

/// The switch's name as the owner reads it.
String ownerSwitchName(String key) => _textOf(key).name;

/// The app mode's name as the owner reads it.
String ownerAppModeName(String wire) => _modeOf(wire).$2;

/// What the owner reads about one switch: its name, what it does on and
/// off, and what turning it each way will do.
typedef _SwitchText = ({
  String name,
  String whenOn,
  String whenOff,
  String turnOn,
  String turnOff,
});

_SwitchText _textOf(String key) => switch (key) {
  'crowning' => (
    name: 'تتويج الشهر',
    whenOn:
        'يعمل: يُتوَّج كل شهر تلقائياً بعد آخر مبارياته، ويستطيع المشرفون '
        'التتويج يدوياً.',
    whenOff:
        'موقوف: لا يُتوَّج أي شهر تلقائياً، ولا يتوّج المشرفون. تستطيع أنت '
        'التتويج يدوياً من «المسابقات الشهرية».',
    turnOn:
        'يعود التتويج التلقائي خلال دقيقتين، فيُتوَّج كل شهر انتهت مبارياته '
        'قبل 3 أيام أو أقل، ويستطيع المشرفون التتويج. الشهر الأقدم تتوّجه '
        'يدوياً. تأكد من صحة النقاط قبل التشغيل.',
    turnOff:
        'يتوقف التتويج التلقائي خلال دقيقتين، ويُرفض تتويج المشرفين. يصلك '
        'تنبيه مرة لكل شهر ينتظر، وتستطيع أنت التتويج يدوياً. لا يُلغى '
        'تتويج تم.',
  ),
  // NK291_06
  'predictions' => (
    name: 'حفظ التوقعات',
    whenOn: 'يعمل: يحفظ اللاعبون توقعاتهم ويعدّلونها حتى بداية المباراة.',
    whenOff:
        'موقوف: لا يُحفظ توقع جديد ولا يُعدَّل توقع، للجميع. التصفح والنتائج '
        'تعمل، والتوقعات المحفوظة باقية.',
    turnOn: 'يعود حفظ التوقعات فوراً من الطلب التالي.',
    turnOff:
        'يُرفض كل توقع جديد أو تعديل فوراً، ويقرأ اللاعب أن الحفظ متوقف '
        'مؤقتاً. لا يُحذف أي توقع محفوظ، والمباريات التي تبدأ أثناء الإيقاف '
        'تُقفل كالمعتاد.',
  ),
  'chat' => (
    name: 'دردشة المواجهات',
    whenOn: 'تعمل: يكتب اللاعبون في دردشة مجموعتهم.',
    whenOff: 'موقوفة: لا تُرسل رسالة جديدة، والرسائل السابقة تُقرأ.',
    turnOn: 'تعود الدردشة فوراً من الطلب التالي.',
    turnOff:
        'تُرفض كل رسالة جديدة فوراً، ويقرأ اللاعب أن الدردشة متوقفة مؤقتاً. '
        'الرسائل السابقة تبقى.',
  ),
  // NK304_01
  'h2h_rounds' => (
    name: 'اعتماد جولات المواجهات',
    whenOn: 'يعمل: تُعتمد الجولات الجديدة تلقائياً ويعتمدها المشرفون.',
    whenOff:
        'موقوف: لا تُعتمد جولة جديدة، لا تلقائياً ولا من المشرفين. الجولات '
        'المعتمدة تُقفل وتُحسم كالمعتاد.',
    turnOn: 'يعود اعتماد الجولات من الدورة التالية، فوراً للمشرفين.',
    turnOff:
        'يتوقف اعتماد الجولات الجديدة خلال دقيقتين، ويُرفض اعتماد المشرفين '
        'فوراً. الجولات المعتمدة تُقفل وتُحسم كالمعتاد.',
  ),
  'h2h_cup' => (
    name: 'كأس المواجهات',
    whenOn: 'يعمل: يُدار الكأس تلقائياً بعد انتهاء جولات الشهر.',
    whenOff:
        'موقوف: لا يُسجَّل متأهل ولا مرحلة ولا نتيجة ولا لقب، وما سُجّل '
        'باقٍ. جولات الشهر التالي تنتظر انتهاء الكأس.',
    turnOn: 'يعود الكأس إلى العمل من الدورة التالية، ويكمل من حيث توقف.',
    turnOff:
        'يتوقف الكأس خلال دقيقتين: لا قرعة ولا نتيجة ولا لقب. لا يُحذف شيء '
        'مما سُجّل، وجولات الشهر التالي تنتظر انتهاءه.',
  ),
  'h2h_cup_crowning' => (
    name: 'تتويج كأس المواجهات',
    whenOn: 'يعمل: يُتوَّج كل مسار بعد نهائيه.',
    whenOff:
        'موقوف: يستمر الكأس ولا يُتوَّج أي مسار. جولات الشهر التالي تنتظر '
        'التتويج.',
    turnOn: 'يعود التتويج من الدورة التالية، فتُتوَّج المسارات المنتظرة.',
    turnOff:
        'يتوقف التتويج خلال دقيقتين، ويستمر الكأس حتى النهائي. لا يُلغى '
        'لقب تم، وجولات الشهر التالي تنتظر.',
  ),
  'week_crowning' => (
    name: 'تتويج الأسبوع',
    whenOn: 'يعمل: يُتوَّج كل أسبوع تلقائياً بعد آخر مبارياته.',
    whenOff:
        'موقوف: لا يُتوَّج أي أسبوع تلقائياً. تستطيع أنت التتويج يدوياً '
        'من «الترتيب والأبطال».',
    turnOn:
        'يعود التتويج التلقائي خلال دقيقتين، فيُتوَّج كل أسبوع انتهت '
        'مبارياته قبل 3 أيام أو أقل. تأكد من صحة النقاط قبل التشغيل.',
    turnOff:
        'يتوقف التتويج التلقائي خلال دقيقتين. يصلك تنبيه مرة لكل أسبوع '
        'ينتظر، وتستطيع أنت التتويج يدوياً. لا يُلغى تتويج تم.',
  ),
  // NKfdl15; NKfrc01: the section's new name.
  'friend_duels' => (
    name: 'تحدّي الغرف',
    whenOn: 'يعمل: تحدّي الغرف في «أصدقائي» متاح للاعبين.',
    whenOff: 'موقوف: تحدّي الغرف مغلق على اللاعبين، وما سُجّل باقٍ.',
    turnOn: 'يُفتح تحدّي الغرف للاعبين من الطلب التالي.',
    turnOff:
        'يُغلق تحدّي الغرف على اللاعبين من الطلب التالي. لا يُحذف شيء مما '
        'سُجّل.',
  ),
  // NKsqd08g3
  'group_duels' => (
    name: 'المواجهات اليومية',
    whenOn:
        'تعمل: تُكتب أيام مواجهات شلل «مواجهات» تلقائياً بعد انتهاء مبارياتها.',
    whenOff:
        'موقوفة: لا يُكتب يوم جديد ولا تبدأ دورة. ما كُتب باقٍ، ولوحتا اليوم '
        'والترتيب تُقرآن كالمعتاد.',
    turnOn:
        'تعود الكتابة من نظرة الخادم التالية (كل 30 دقيقة)، فتُكتب الأيام '
        'الجاهزة المتراكمة بالترتيب بنتائجها الفعلية. تأكد أن الهجرة 0245 '
        'طُبّقت على القاعدة قبل التشغيل.',
    turnOff:
        'تتوقف الكتابة من النظرة التالية. لا يُحذف شيء مما كُتب، وتنتظر '
        'الأيام الجاهزة حتى تعيد المفتاح.',
  ),
  _ => (
    name: key,
    whenOn: 'يعمل',
    whenOff: 'موقوف',
    turnOn: 'يعود المفتاح إلى العمل.',
    turnOff: 'يتوقف المفتاح.',
  ),
};

String _byLabel(String? by) => switch (by) {
  OwnerSwitchDto.byYou => 'بواسطتك',
  OwnerSwitchDto.byOtherOwner => 'بواسطة المالك الآخر',
  OwnerSwitchDto.bySqlEditor => 'من محرر SQL',
  _ => '',
};

// NKrdm08b
/// The shares offered for a switch that takes one.
const List<int> _rolloutChoices = <int>[5, 10, 25, 50, 100];

// NKadm03cb_01
/// The confirmation of turning a switch, shared by the switches page and the
/// league's management: the reason, or null when the owner cancels.
Future<String?> confirmOwnerSwitch(
  BuildContext context,
  String key, {
  required bool on,
}) {
  final _SwitchText text = _textOf(key);
  return showAdminConfirmSheet(
    context,
    title: on ? 'تشغيل «${text.name}»' : 'إيقاف «${text.name}»',
    impact: on ? text.turnOn : text.turnOff,
    confirmLabel: on ? 'شغّل' : 'أوقف',
    askReason: true,
    destructive: !on,
    hold: !on && _isCriticalSwitch(key),
    reasonMaxLength: ownerSwitchReasonMaxLength,
  );
}

/// The owners' switches tab.
class OwnerSwitchesSection extends ConsumerStatefulWidget {
  /// Creates the section.
  const OwnerSwitchesSection({super.key, this.part});

  // NKadm03a_02
  /// The one part to draw; all of them when null.
  final OwnerSwitchesPart? part;

  @override
  ConsumerState<OwnerSwitchesSection> createState() =>
      _OwnerSwitchesSectionState();
}

class _OwnerSwitchesSectionState extends ConsumerState<OwnerSwitchesSection> {
  // NKadm03ca_03
  /// The key of the switch being sent; every button waits for it.
  String? _sending;

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _turn(OwnerSwitchDto line, bool on) async {
    final _SwitchText text = _textOf(line.key);
    // NKadm03cb_02
    final String? reason = await confirmOwnerSwitch(context, line.key, on: on);
    if (reason == null || !mounted) return;
    setState(() => _sending = line.key);
    final Result<OwnerSwitchDto> result = await ref
        .read(adminApiProvider)
        .setOwnerSwitch(line.key, on: on, reason: reason);
    if (!mounted) return;
    setState(() => _sending = null);
    switch (result) {
      case Ok<OwnerSwitchDto>(:final value):
        _say(value.isOn ? 'شُغّل «${text.name}»' : 'أُوقف «${text.name}»');
        ref.invalidate(ownerSwitchesProvider);
      case Err<OwnerSwitchDto>(:final error):
        _say(ErrorPresenter.message(error));
    }
  }

  // NKrdm08b
  Future<void> _share(OwnerSwitchDto line, int percent) async {
    final _SwitchText text = _textOf(line.key);
    final String? reason = await showAdminConfirmSheet(
      context,
      title: 'شريحة «${text.name}»: \u200E$percent%',
      impact:
          'حين يكون المفتاح مشغّلاً يُتاح لهذه النسبة من اللاعبين من الطلب '
          'التالي، ومن هو خارجها يقرأ أنه مغلق. لا يُحذف شيء مما سُجّل.',
      confirmLabel: 'غيّر الشريحة',
      askReason: true,
      destructive: percent < (line.rolloutPercent ?? 100),
      reasonMaxLength: ownerSwitchReasonMaxLength,
    );
    if (reason == null || !mounted) return;
    setState(() => _sending = line.key);
    final Result<OwnerSwitchDto> result = await ref
        .read(adminApiProvider)
        .setOwnerRollout(line.key, percent: percent, reason: reason);
    if (!mounted) return;
    setState(() => _sending = null);
    switch (result) {
      case Ok<OwnerSwitchDto>():
        _say('صارت شريحة «${text.name}»: \u200E$percent%');
        ref.invalidate(ownerSwitchesProvider);
      case Err<OwnerSwitchDto>(:final error):
        _say(ErrorPresenter.message(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // NKadm03a_03
    final OwnerSwitchesPart? part = widget.part;
    // The mode and the build floors have reads of their own: a failed read
    // of the switches does not hide them.
    if (part == OwnerSwitchesPart.mode || part == OwnerSwitchesPart.release) {
      return ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        children: <Widget>[
          if (part == OwnerSwitchesPart.mode)
            const _AppModeCard()
          else
            const AppReleaseCard(),
        ],
      );
    }
    final AsyncValue<OwnerSwitchesDto> state = ref.watch(ownerSwitchesProvider);
    return state.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (Object e, _) => ListView(
        children: <Widget>[
          AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  ErrorPresenter.messageOf(e),
                  key: const Key('admin.switches.loadError'),
                  style: TextStyle(color: tokens.errorText),
                ),
                TextButton(
                  key: const Key('admin.switches.retry'),
                  onPressed: () => ref.invalidate(ownerSwitchesProvider),
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ],
      ),
      data: (OwnerSwitchesDto data) => ListView(
        key: const Key('admin.switches.list'),
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        children: <Widget>[
          const AdminSectionHeader(
            title: 'مفاتيح التشغيل',
            subtitle:
                'مفاتيح الطوارئ بيدك وبيد المالك الآخر وحدكما. لا يتغير مفتاح '
                'إلا بسبب، ويبقى من غيّره ومتى. يقرأ الخادم المفتاح في كل '
                'دورة، فلا يحتاج التغيير إعادة نشر.',
          ),
          // script 292: the app's mode, above the switches.
          if (part == null) const _AppModeCard(),
          for (final OwnerSwitchDto line in _criticalFirst(data.switches))
            // NKadm03a_04
            if (part == null || ownerSwitchPartOf(line.key) == part)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                // NKadm03cb_03
                child: OwnerSwitchCard(
                  line: line,
                  busy: _sending != null,
                  sending: _sending == line.key,
                  onChanged: (bool on) => unawaited(_turn(line, on)),
                  onRollout: (int percent) => unawaited(_share(line, percent)),
                ),
              ),
          // NK293_01
          // script 293: the build floor of each channel (APK and Play),
          // within reach in an emergency: clearing it lets the blocked
          // players in again, with no release.
          // NKadm03a_05
          if (part == null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            const AppReleaseCard(),
          ],
        ],
      ),
    );
  }
}

// NKadm03ca_04
/// A red line round a card whose action is critical.
class _DangerFrame extends StatelessWidget {
  const _DangerFrame({required this.critical, required this.child});

  final bool critical;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!critical) return child;
    return DecoratedBox(
      key: const Key('admin.switches.criticalFrame'),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: AppRadius.brCard,
        border: Border.all(color: context.tokens.error, width: 1.5),
      ),
      child: child,
    );
  }
}

// NKadm03cb_04
/// One switch: its name and state, what it does now, its last change, and the
/// button that turns it.
class OwnerSwitchCard extends StatelessWidget {
  /// Creates the card.
  const OwnerSwitchCard({
    super.key,
    required this.line,
    required this.busy,
    required this.sending,
    required this.onChanged,
    this.keyPrefix = 'admin.switches.',
    this.onRollout,
  });

  // NKrdm08b
  /// Asked to open the switch to this share; null draws no share control.
  final ValueChanged<int>? onRollout;

  /// The switch as the server reports it.
  final OwnerSwitchDto line;

  /// Whether any switch is being sent: the button waits.
  final bool busy;

  /// Whether this switch is the one being sent.
  final bool sending;

  /// Asked to turn the switch to the given value.
  final ValueChanged<bool> onChanged;

  /// What the keys of the button and its two lines start with.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final _SwitchText text = _textOf(line.key);
    final bool critical = _isCriticalSwitch(line.key);
    final String? reason = line.reason;
    final String by = _byLabel(line.changedBy);
    final String changed = reason == null && line.changedBy == null
        ? 'لم يتغير منذ إنشائه'
        : 'آخر تغيير: ${<String>[if (by.isNotEmpty) by, formatTimestamp(context, line.changedAt.toIso8601String()), if (reason != null) 'السبب: $reason'].join(' · ')}';
    return _DangerFrame(
      critical: critical,
      child: AdminCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Text(
                    text.name,
                    style: context.text.titleSmall?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                AdminStatusPill(on: line.isOn),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              line.isOn ? text.whenOn : text.whenOff,
              // NKadm03cb_05
              key: Key('$keyPrefix${line.key}.state'),
              style: context.text.bodySmall?.copyWith(
                color: line.isOn ? tokens.textSecondary : tokens.errorText,
                fontWeight: line.isOn ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              changed,
              // NKadm03cb_06
              key: Key('$keyPrefix${line.key}.changed'),
              style: context.text.bodySmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            // NKrdm08b
            if (onRollout != null && line.rolloutPercent != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'متاح لـ \u200E${line.rolloutPercent}% من اللاعبين حين يعمل',
                key: Key('$keyPrefix${line.key}.share'),
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  for (final int share in _rolloutChoices)
                    ChoiceChip(
                      key: Key('$keyPrefix${line.key}.share.$share'),
                      label: Text('\u200E$share%'),
                      selected: line.rolloutPercent == share,
                      onSelected: busy || line.rolloutPercent == share
                          ? null
                          : (_) => onRollout?.call(share),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              // NKadm03cb_07
              key: Key('$keyPrefix${line.key}'),
              label: line.isOn ? 'إيقاف' : 'تشغيل',
              variant: !line.isOn
                  ? AppButtonVariant.primary
                  : critical
                  ? AppButtonVariant.danger
                  : AppButtonVariant.secondary,
              size: AppButtonSize.small,
              loading: sending,
              onPressed: busy ? null : () => onChanged(!line.isOn),
            ),
          ],
        ),
      ),
    );
  }
}

// NK292_10
/// `GET /owner/mode` (script 292).
final ownerAppModeProvider = FutureProvider.autoDispose<AppModeDto>((
  ref,
) async {
  return switch (await ref.watch(adminApiProvider).ownerAppMode()) {
    Ok<AppModeDto>(:final value) => value,
    Err<AppModeDto>(:final error) => throw error,
  };
});

/// Each mode: its name, what the players get, and what setting it does.
const List<(String, String, String, String)> _modes = [
  (
    AppModeDto.normal,
    'عادي',
    'كل شيء يعمل.',
    'يعود كل شيء للعمل خلال 10 ثوانٍ.',
  ),
  (
    AppModeDto.readOnly,
    'قراءة فقط',
    'يتصفح اللاعبون النتائج والترتيب. حفظ التوقعات والدردشة والمجموعات '
        'والاسم والصورة متوقفة. الدخول والدعم وحذف الحساب تعمل.',
    'خلال 10 ثوانٍ يقرأ كل لاعب يحاول الحفظ أن نُخبة في وضع الصيانة. '
        'المشرفون مستثنون ليختبروا، والمهام المجدولة تستمر (أوقفها '
        'بمفاتيحها).',
  ),
  (
    AppModeDto.closed,
    'مغلق',
    'لا يعمل للاعبين إلا الدخول وحذف الحساب.',
    'خلال 10 ثوانٍ يقرأ كل لاعب أن نُخبة متوقفة مؤقتاً للصيانة. المشرفون '
        'مستثنون، والمهام المجدولة تستمر (أوقفها بمفاتيحها).',
  ),
];

(String, String, String, String) _modeOf(String wire) => _modes.firstWhere(
  ((String, String, String, String) m) => m.$1 == wire,
  orElse: () => (wire, wire, '', ''),
);

/// «وضع التطبيق»: normal, read only or closed, always for a reason
/// (script 292).
class _AppModeCard extends ConsumerStatefulWidget {
  const _AppModeCard();

  @override
  ConsumerState<_AppModeCard> createState() => _AppModeCardState();
}

class _AppModeCardState extends ConsumerState<_AppModeCard> {
  bool _busy = false;

  Future<void> _set(String wire) async {
    final (String, String, String, String) mode = _modeOf(wire);
    final String? reason = await showAdminConfirmSheet(
      context,
      title: 'وضع التطبيق: ${mode.$2}',
      impact: mode.$4,
      confirmLabel: 'غيّر الوضع',
      askReason: true,
      destructive: wire != AppModeDto.normal,
      // Back to normal is never held: it is the way out.
      hold: wire != AppModeDto.normal,
      reasonMaxLength: ownerSwitchReasonMaxLength,
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    final Result<AppModeDto> result = await ref
        .read(adminApiProvider)
        .setOwnerAppMode(wire, reason: reason);
    if (!mounted) return;
    setState(() => _busy = false);
    final String text = switch (result) {
      Ok<AppModeDto>() => 'صار وضع التطبيق: ${mode.$2}',
      Err<AppModeDto>(:final error) => ErrorPresenter.message(error),
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    ref.invalidate(ownerAppModeProvider);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final AsyncValue<AppModeDto> state = ref.watch(ownerAppModeProvider);
    final Widget body = state.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(AppSpacing.sm),
        child: LinearProgressIndicator(),
      ),
      error: (Object e, _) => Text(
        ErrorPresenter.messageOf(e),
        key: const Key('admin.mode.loadError'),
        style: TextStyle(color: tokens.errorText),
      ),
      data: (AppModeDto data) {
        final (String, String, String, String) now = _modeOf(data.mode);
        final String? reason = data.reason;
        final String by = _byLabel(data.changedBy);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              now.$3,
              key: const Key('admin.mode.state'),
              style: context.text.bodySmall?.copyWith(
                color: data.mode == AppModeDto.normal
                    ? tokens.textSecondary
                    : tokens.errorText,
                fontWeight: data.mode == AppModeDto.normal
                    ? FontWeight.w400
                    : FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final (String, String, String, String) m in _modes)
                  ChoiceChip(
                    key: Key('admin.mode.${m.$1}'),
                    label: Text(m.$2),
                    selected: data.mode == m.$1,
                    onSelected: _busy || data.mode == m.$1
                        ? null
                        : (_) => unawaited(_set(m.$1)),
                  ),
              ],
            ),
            if (reason != null || data.changedBy != null) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              // NKadm03ca_14
              Text(
                'آخر تغيير: ${<String>[if (by.isNotEmpty) by, formatTimestamp(context, data.changedAt.toIso8601String()), if (reason != null) 'السبب: $reason'].join(' · ')}',
                key: const Key('admin.mode.changed'),
                style: context.text.bodySmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ],
        );
      },
    );
    // NKadm03ca_05
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: _DangerFrame(
        critical: true,
        child: AdminCard(
          key: const Key('admin.mode.card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'وضع التطبيق',
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  // A failed read shows no state at all.
                  if (state case AsyncData<AppModeDto>(:final value))
                    value.mode == AppModeDto.normal
                        ? const AdminStatusPill(on: true)
                        : const AppBadge(
                            label: 'صيانة',
                            tone: AppBadgeTone.danger,
                          ),
                ],
              ),
              // NKadm03ca_15
              const SizedBox(height: AppSpacing.xs),
              body,
            ],
          ),
        ),
      ),
    );
  }
}
