/// The confirmation sheet of the admin redesign (adm01b): what the action
/// does, a reason where the server keeps one, and for a critical action a
/// press held for [adminHoldDuration]. A screen reader or a keyboard cannot
/// hold, so they confirm twice instead.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_sizes.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/ui/app_bottom_sheet.dart';
import '../../../core/ui/app_button.dart';

/// How long a critical action is pressed.
const Duration adminHoldDuration = Duration(milliseconds: 1500);

/// Null when dismissed; otherwise the trimmed reason, which is empty when
/// [askReason] is false. A [hold] action is always drawn as dangerous.
Future<String?> showAdminConfirmSheet(
  BuildContext context, {
  required String title,
  required String impact,
  required String confirmLabel,
  bool askReason = false,
  bool destructive = false,
  bool hold = false,
  int reasonMaxLength = 200,
}) {
  return AppBottomSheet.show<String>(
    context,
    builder: (_) => _ConfirmBody(
      title: title,
      impact: impact,
      confirmLabel: confirmLabel,
      askReason: askReason,
      destructive: destructive,
      hold: hold,
      reasonMaxLength: reasonMaxLength,
    ),
  );
}

class _ConfirmBody extends StatefulWidget {
  const _ConfirmBody({
    required this.title,
    required this.impact,
    required this.confirmLabel,
    required this.askReason,
    required this.destructive,
    required this.hold,
    required this.reasonMaxLength,
  });

  final String title;
  final String impact;
  final String confirmLabel;
  final bool askReason;
  final bool destructive;
  final bool hold;
  final int reasonMaxLength;

  @override
  State<_ConfirmBody> createState() => _ConfirmBodyState();
}

class _ConfirmBodyState extends State<_ConfirmBody> {
  final TextEditingController _reason = TextEditingController();
  bool _done = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_done) return;
    _done = true;
    Navigator.of(context).pop<String>(_reason.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // Flexible and scrolling: large text with the keyboard up must not
    // overflow the sheet.
    return Flexible(
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: _reason,
          builder: (context, _) {
            final bool ready =
                !widget.askReason || _reason.text.trim().isNotEmpty;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.title,
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  widget.impact,
                  key: const Key('admin.confirm.impact'),
                  style: context.text.bodyMedium?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                if (widget.askReason) ...<Widget>[
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    key: const Key('admin.confirm.reason'),
                    controller: _reason,
                    maxLength: widget.reasonMaxLength,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'السبب'),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                if (widget.hold)
                  _HoldButton(
                    key: const Key('admin.confirm.ok'),
                    label: widget.confirmLabel,
                    enabled: ready,
                    onConfirmed: _confirm,
                  )
                else
                  AppButton(
                    key: const Key('admin.confirm.ok'),
                    label: widget.confirmLabel,
                    variant: widget.destructive
                        ? AppButtonVariant.danger
                        : AppButtonVariant.primary,
                    size: AppButtonSize.medium,
                    onPressed: ready ? _confirm : null,
                  ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  key: const Key('admin.confirm.cancel'),
                  label: 'إلغاء',
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.medium,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HoldButton extends StatefulWidget {
  const _HoldButton({
    super.key,
    required this.label,
    required this.enabled,
    required this.onConfirmed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onConfirmed;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold;
  bool _armed = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _hold = AnimationController(
      vsync: this,
      duration: adminHoldDuration,
      // The hold is a safeguard, not decoration: "remove animations" must
      // not shorten it to a tap.
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener(_onStatus);
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    unawaited(HapticFeedback.mediumImpact());
    widget.onConfirmed();
  }

  void _release() {
    if (!_hold.isCompleted) _hold.reset();
  }

  /// The screen reader's and keyboard's way: once to arm, again to confirm.
  void _activate() {
    if (!widget.enabled) return;
    if (_armed) {
      widget.onConfirmed();
    } else {
      setState(() => _armed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color ink = context.scheme.onError;
    final String label = _armed
        ? 'تأكيد نهائي: ${widget.label}'
        : 'اضغط مطوّلًا: ${widget.label}';
    return Semantics(
      container: true,
      button: true,
      enabled: widget.enabled,
      liveRegion: _armed,
      label: label,
      onTap: widget.enabled ? _activate : null,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: widget.enabled,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (bool value) => setState(() => _focused = value),
        child: GestureDetector(
          onTapDown: widget.enabled ? (_) => _hold.forward(from: 0) : null,
          onTapUp: widget.enabled ? (_) => _release() : null,
          onTapCancel: widget.enabled ? _release : null,
          child: Opacity(
            opacity: widget.enabled ? 1 : 0.5,
            child: Container(
              foregroundDecoration: _focused
                  ? BoxDecoration(
                      borderRadius: AppRadius.brMd,
                      border: Border.all(color: tokens.textPrimary, width: 2),
                    )
                  : null,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: tokens.errorFill,
                borderRadius: AppRadius.brMd,
              ),
              child: Stack(
                fit: StackFit.passthrough,
                children: <Widget>[
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _hold,
                      builder: (context, _) => FractionallySizedBox(
                        alignment: AlignmentDirectional.centerStart,
                        widthFactor: _hold.value,
                        child: const ColoredBox(color: Colors.black38),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSizes.controlLg,
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: context.text.labelLarge?.copyWith(color: ink),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
