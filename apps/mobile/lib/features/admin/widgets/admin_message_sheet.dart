/// The message to one player from his page (adm06ba): support writes first,
/// in the support conversation, and a refusal stays inside the sheet.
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

// NKadm06ba_sheet
/// The server takes 1 to 2000 characters once trimmed.
const int adminMessageMaxLength = 2000;

/// True once the message is stored; null when dismissed.
Future<bool?> showAdminMessageSheet(
  BuildContext context, {
  required String playerId,
  required String playerName,
}) => AppBottomSheet.show<bool>(
  context,
  builder: (_) => _MessageBody(playerId: playerId, playerName: playerName),
);

class _MessageBody extends ConsumerStatefulWidget {
  const _MessageBody({required this.playerId, required this.playerName});

  final String playerId;
  final String playerName;

  @override
  ConsumerState<_MessageBody> createState() => _MessageBodyState();
}

class _MessageBodyState extends ConsumerState<_MessageBody> {
  final TextEditingController _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final String text = _text.text.trim();
    if (_busy || text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final Result<SupportMessageDto> result = await ref
        .read(adminApiProvider)
        .messagePlayer(widget.playerId, text);
    if (!mounted) return;
    switch (result) {
      case Ok<SupportMessageDto>():
        Navigator.of(context).pop<bool>(true);
      case Err<SupportMessageDto>(:final error):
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
            listenable: _text,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'مراسلة «${widget.playerName}»',
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'تصله في محادثة الدعم من «دعم نُخبة» مع إشعار.',
                  style: context.text.bodyMedium?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  key: const Key('admin.message.field'),
                  controller: _text,
                  enabled: !_busy,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: adminMessageMaxLength,
                  decoration: const InputDecoration(labelText: 'الرسالة'),
                ),
                if (_error case final String error)
                  Text(
                    error,
                    key: const Key('admin.message.error'),
                    style: TextStyle(color: tokens.errorText),
                  ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  key: const Key('admin.message.send'),
                  label: 'إرسال',
                  size: AppButtonSize.medium,
                  loading: _busy,
                  onPressed: _busy || _text.text.trim().isEmpty
                      ? null
                      : () => unawaited(_send()),
                ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  key: const Key('admin.message.cancel'),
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
