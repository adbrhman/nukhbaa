/// The rename of one player from his page (adm06bb): the new name and the
/// reason, and a refusal (a name another player holds) stays in the sheet.
library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../core/design/app_spacing.dart';
import '../../../core/design/app_tokens.dart';
import '../../../core/error/error_presenter.dart';
import '../../../core/providers.dart';
import '../../../core/ui/app_bottom_sheet.dart';
import '../../../core/ui/app_button.dart';

// NKadm06bb_sheet
/// The renamed account once the server takes it; null when dismissed.
Future<UserSummaryDto?> showAdminRenameSheet(
  BuildContext context, {
  required String userId,
  required String currentName,
}) => AppBottomSheet.show<UserSummaryDto>(
  context,
  builder: (_) => _RenameBody(userId: userId, currentName: currentName),
);

class _RenameBody extends ConsumerStatefulWidget {
  const _RenameBody({required this.userId, required this.currentName});

  final String userId;
  final String currentName;

  @override
  ConsumerState<_RenameBody> createState() => _RenameBodyState();
}

class _RenameBodyState extends ConsumerState<_RenameBody> {
  late final TextEditingController _name = TextEditingController(
    text: widget.currentName,
  );
  final TextEditingController _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _ready =>
      _name.text.trim().isNotEmpty && _reason.text.trim().isNotEmpty;

  @override
  void dispose() {
    _name.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_ready) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final Result<UserSummaryDto> result = await ref
        .read(adminApiProvider)
        .renameUser(
          widget.userId,
          displayName: _name.text.trim(),
          reason: _reason.text.trim(),
        );
    if (!mounted) return;
    switch (result) {
      case Ok<UserSummaryDto>(:final value):
        Navigator.of(context).pop<UserSummaryDto>(value);
      case Err<UserSummaryDto>(:final error):
        setState(() {
          _busy = false;
          _error = ErrorPresenter.message(error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    // Flexible and scrolling: large text with the keyboard up must not
    // overflow the sheet.
    return Flexible(
      child: PopScope(
        canPop: !_busy,
        child: SingleChildScrollView(
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[_name, _reason]),
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'تعديل الاسم',
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  key: const Key('admin.users.nameField'),
                  controller: _name,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'الاسم الجديد'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  key: const Key('admin.users.reasonField'),
                  controller: _reason,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'السبب'),
                ),
                if (_error case final String error) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    error,
                    key: const Key('admin.users.renameMessage'),
                    style: TextStyle(color: tokens.errorText),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  key: const Key('admin.users.rename'),
                  label: 'حفظ الاسم',
                  size: AppButtonSize.medium,
                  loading: _busy,
                  onPressed: _busy || !_ready ? null : () => unawaited(_save()),
                ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  key: const Key('admin.users.renameCancel'),
                  label: 'إلغاء',
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.medium,
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
