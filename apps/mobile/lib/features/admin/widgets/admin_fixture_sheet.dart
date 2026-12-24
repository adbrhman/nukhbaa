/// A match's sheet (NKadm05ba): edit, predictions, hide or show, merge, and
/// the delete on its own at the end. It only says which was picked.
library;

import 'package:flutter/material.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/ui/app_bottom_sheet.dart';
import '../../../core/ui/app_button.dart';
import 'admin_ui_kit.dart';

enum AdminFixtureAction { edit, predictions, toggleHidden, merge, delete }

/// The picked action; null when the sheet is dismissed.
Future<AdminFixtureAction?> showAdminFixtureSheet(
  BuildContext context, {
  required String fixtureId,
  required String title,
  required String subtitle,
  required bool hidden,
  required bool canMerge,
}) {
  return AppBottomSheet.show<AdminFixtureAction>(
    context,
    builder: (BuildContext sheet) {
      final AppTokens t = sheet.tokens;
      void pick(AdminFixtureAction action) =>
          Navigator.of(sheet).pop<AdminFixtureAction>(action);
      Widget row(
        AdminFixtureAction action,
        String name,
        String label,
        IconData icon,
      ) => AdminSectionRow(
        key: Key('admin.matches.$name.$fixtureId'),
        title: label,
        icon: icon,
        onTap: () => pick(action),
      );
      // Scrolls at large text.
      return Flexible(
        child: SingleChildScrollView(
          child: Column(
            key: const Key('admin.matches.sheet'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                title,
                style: sheet.text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: t.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                subtitle,
                style: sheet.text.bodySmall?.copyWith(color: t.textSecondary),
              ),
              const SizedBox(height: AppSpacing.md),
              row(
                AdminFixtureAction.edit,
                'edit',
                'تعديل',
                Icons.edit_calendar_outlined,
              ),
              row(
                AdminFixtureAction.predictions,
                'predictions',
                'التوقعات',
                Icons.rule_folder_rounded,
              ),
              row(
                AdminFixtureAction.toggleHidden,
                'toggle',
                hidden ? 'إظهار' : 'إخفاء',
                hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              if (canMerge)
                row(
                  AdminFixtureAction.merge,
                  'merge',
                  'دمج',
                  Icons.merge_type_rounded,
                ),
              Divider(height: AppSpacing.xxl, color: t.border),
              AppButton(
                key: Key('admin.matches.delete.$fixtureId'),
                label: 'حذف المباراة',
                variant: AppButtonVariant.danger,
                size: AppButtonSize.medium,
                onPressed: () => pick(AdminFixtureAction.delete),
              ),
            ],
          ),
        ),
      );
    },
  );
}
