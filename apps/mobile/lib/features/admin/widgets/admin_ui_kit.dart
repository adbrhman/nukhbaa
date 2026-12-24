library;

import 'package:flutter/material.dart';

import '../../../core/design/app_radius.dart';
import '../../../core/design/app_sizes.dart';
import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/error/error_presenter.dart';
import '../../../core/ui/accessible_date_picker.dart';
import '../../../core/ui/app_badge.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/app_skeleton.dart';
import '../../../core/ui/forward_chevron.dart';

class AdminSectionHeader extends StatelessWidget {
  const AdminSectionHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: context.text.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: t.textPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle!,
              style: context.text.bodySmall?.copyWith(color: t.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: padding ?? const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: AppRadius.brCard,
        border: Border.all(color: t.border),
        boxShadow: t.shadowSm,
      ),
      child: child,
    );
  }
}

class AdminTextField extends StatelessWidget {
  const AdminTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.prefixIcon,
    this.keyboardType,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String hint;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // The fill and the outlines come from the theme's inputDecorationTheme:
    // its outline reaches 3:1 on the fill, where the hairline `border` token
    // this kit drew sat at 1.24:1 and the fields all but vanished (UI-22).
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      enabled: enabled,
      style: context.text.bodyMedium?.copyWith(color: t.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, color: t.textSecondary, size: AppSizes.iconMd),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
      ),
    );
  }
}

class AdminPrimaryButton extends StatelessWidget {
  const AdminPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.loading = false,
    required this.onPressed,
  });

  final String label;
  final IconData? icon;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: t.primary,
        foregroundColor: t.onPrimary,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brButton),
      ),
      onPressed: onPressed,
      child: loading
          ? SizedBox(
              width: AppSizes.iconSm,
              height: AppSizes.iconSm,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: t.onPrimary,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: AppSizes.iconSm),
                  const SizedBox(width: AppSpacing.sm),
                ],
                // A long label wraps at large text (script 200, primary).
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    );
  }
}

class AdminSecondaryButton extends StatelessWidget {
  const AdminSecondaryButton({
    super.key,
    required this.label,
    this.icon,
    this.loading = false,
    required this.onPressed,
    this.semanticsLabel,
  });

  final String label;

  /// What a screen reader hears instead of [label], when the same
  /// button repeats down a list: the label and what it acts on
  /// (Accessibility Scanner, script 272). Null reads [label].
  final String? semanticsLabel;
  final IconData? icon;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.primaryText,
        side: BorderSide(color: t.primary.withValues(alpha: 0.5)),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.brButton),
      ),
      onPressed: onPressed,
      child: loading
          ? SizedBox(
              width: AppSizes.iconSm,
              height: AppSizes.iconSm,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: t.primary,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: AppSizes.iconSm),
                  const SizedBox(width: AppSpacing.sm),
                ],
                // A long label wraps at large text (script 200, secondary).
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    semanticsLabel: semanticsLabel,
                  ),
                ),
              ],
            ),
    );
  }
}

class AdminErrorBanner extends StatelessWidget {
  const AdminErrorBanner({super.key, required this.message, this.detail});

  final String message;

  /// A second, quieter line under [message] that names what failed (which
  /// source did not load, which action did not go through).
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: t.errorContainer,
        borderRadius: AppRadius.brButton,
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: t.error,
            size: AppSizes.iconSm,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: context.text.bodySmall?.copyWith(color: t.errorText),
                ),
                if (detail != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    detail!,
                    style: context.text.labelSmall?.copyWith(
                      color: t.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AdminSuccessBanner extends StatelessWidget {
  const AdminSuccessBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      // Green is success across the app; this banner was blue (UI-23).
      decoration: BoxDecoration(
        color: t.successContainer,
        borderRadius: AppRadius.brButton,
      ),
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            color: t.success,
            size: AppSizes.iconSm,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: context.text.bodySmall?.copyWith(color: t.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// The state of a switch or a service: a dot and the words, so it is never
/// told by colour alone (admin redesign, adm01a).
class AdminStatusPill extends StatelessWidget {
  const AdminStatusPill({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    return AppBadge(
      label: on ? 'يعمل' : 'موقوف',
      tone: on ? AppBadgeTone.success : AppBadgeTone.danger,
      icon: Icons.circle,
    );
  }
}

/// The least height of an [AdminSectionRow].
const double adminSectionRowHeight = 56;

/// A row that opens a section (admin redesign, adm01c): its name, a line that
/// says how it stands, and a forward chevron. The whole row is the target.
class AdminSectionRow extends StatelessWidget {
  const AdminSectionRow({
    super.key,
    required this.title,
    required this.onTap,
    this.icon,
    this.status,
    this.trailing,
  });

  final String title;
  final VoidCallback onTap;
  final IconData? icon;

  /// The state in words, so it is never told by colour alone.
  final String? status;

  /// A short mark before the chevron, such as a count or a status pill.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: Semantics(
        button: true,
        // Transparent: a card's colour would hide the ink.
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.brButton,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: adminSectionRowHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, color: t.textSecondary, size: AppSizes.iconMd),
                      const SizedBox(width: AppSpacing.md),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: context.text.bodyMedium?.copyWith(
                              color: t.textPrimary,
                            ),
                          ),
                          if (status != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              status!,
                              style: context.text.bodySmall?.copyWith(
                                color: t.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: AppSpacing.sm),
                      // Capped: at large text the mark must not starve the name.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: trailing,
                      ),
                    ],
                    const SizedBox(width: AppSpacing.sm),
                    ForwardChevron(color: t.textSecondary),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Placeholders shaped like [AdminSectionRow]s while a list is loading (admin
/// redesign, adm01d). A column, so it sits inside a screen's own scroll view.
class AdminSkeletonRows extends StatelessWidget {
  const AdminSkeletonRows({super.key, this.rows = 3}) : assert(rows > 0);

  final int rows;

  @override
  Widget build(BuildContext context) {
    // One announcement for the whole block: the bars say nothing on their own.
    return Semantics(
      container: true,
      label: 'جارٍ التحميل…',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (int i = 0; i < rows; i++) ...[
              if (i > 0) const SizedBox(height: AppSpacing.sm),
              const AppSkeleton(
                height: adminSectionRowHeight,
                borderRadius: AppRadius.brButton,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A read that failed inside a screen (admin redesign, adm01d): what did not
/// load, why, and «إعادة المحاولة». A failure is never drawn as a zero or as
/// an empty list. For a whole screen that failed use `AppErrorState`.
class AdminFailureCard extends StatelessWidget {
  const AdminFailureCard({
    super.key,
    required this.title,
    required this.error,
    required this.onRetry,
    this.retrying = false,
    this.retryKey,
  });

  /// What did not load, in words.
  final String title;

  /// Whatever the provider threw; only `ErrorPresenter` words reach the screen.
  final Object error;

  final VoidCallback onRetry;

  /// Pass the provider's `isLoading`: on a refresh Riverpod keeps drawing the
  /// error, so without this the press looks ignored.
  final bool retrying;

  /// The retry button's key.
  final Key? retryKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AdminCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Announced when it appears, not only drawn.
          Semantics(
            container: true,
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: t.error,
                  size: AppSizes.iconMd,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: context.text.bodyMedium?.copyWith(
                          color: t.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        ErrorPresenter.messageOf(error),
                        style: context.text.bodySmall?.copyWith(
                          color: t.errorText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            key: retryKey,
            label: 'إعادة المحاولة',
            icon: Icons.refresh_rounded,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.medium,
            loading: retrying,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class AdminEmptyState extends StatelessWidget {
  const AdminEmptyState({super.key, required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          Icon(icon, size: 32, color: t.textMuted),
          const SizedBox(height: AppSpacing.sm),
          Text(
            title,
            style: context.text.bodyMedium?.copyWith(color: t.textMuted),
          ),
        ],
      ),
    );
  }
}

class AdminListRow extends StatelessWidget {
  const AdminListRow({
    super.key,
    required this.leadingIcon,
    required this.leadingColor,
    required this.title,
    this.trailing,
  });

  final IconData leadingIcon;
  final Color leadingColor;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(leadingIcon, color: leadingColor, size: AppSizes.iconMd),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodyMedium?.copyWith(color: t.textPrimary),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// زر موحّد لاختيار تاريخ ووقت (يفتح showDatePicker ثم showTimePicker)،
/// ويعرض القيمة المنسّقة أو نص بديل قبل الاختيار.
class AdminDateTimeField extends StatelessWidget {
  const AdminDateTimeField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.placeholder,
    this.enabled = true,
    this.icon = Icons.event_outlined,
  });

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String placeholder;
  final bool enabled;
  final IconData icon;

  static String format(DateTime local) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _pick(BuildContext context) async {
    final DateTime now = DateTime.now();
    final DateTime? date = await showAccessibleDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !context.mounted) return;
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: value == null
          ? TimeOfDay.fromDateTime(now)
          : TimeOfDay.fromDateTime(value!),
    );
    if (time == null || !context.mounted) return;
    onChanged(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminSecondaryButton(
      label: value == null ? placeholder : format(value!),
      icon: icon,
      onPressed: enabled ? () => _pick(context) : null,
    );
  }
}
