/// The form that opens a friend duel room in a league (docs/handoff/
/// friends-duels-plan.md, fdl26): a name and an even number of seats from 10
/// to 20. The server checks both again and decides who may create; a refusal
/// is shown here in words and the form stays as it was.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

// NKfdl26
/// The screen's title.
const String _title = 'غرفة جديدة';

/// The name field's label.
const String _nameLabel = 'اسم الغرفة';

/// Above the seat choices.
const String _sizeLabel = 'عدد اللاعبين';

/// What happens after the room is made.
const String _hint =
    'يدخل أعضاء دوريك الغرفة حتى يكتمل العدد، ثم يراجعها مالك التطبيق '
    'قبل أن تبدأ المواجهات. أنت أول لاعب فيها.';

/// The submit button.
const String _submitLabel = 'أنشئ الغرفة';

/// Creates a room in the league [groupId] and pops with it.
class CreateFriendDuelScreen extends ConsumerStatefulWidget {
  /// Creates the form for the league [groupId].
  const CreateFriendDuelScreen({required this.groupId, super.key});

  /// The league the room is made in.
  final String groupId;

  @override
  ConsumerState<CreateFriendDuelScreen> createState() =>
      _CreateFriendDuelScreenState();
}

class _CreateFriendDuelScreenState
    extends ConsumerState<CreateFriendDuelScreen> {
  final TextEditingController _name = TextEditingController();
  int _size = friendDuelSizes.first;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final String name = _name.text.trim();
    if (name.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final Result<FriendDuelDto> result = await ref
        .read(friendDuelsApiProvider)
        .create(widget.groupId, name: name, size: _size);
    if (!mounted) return;
    switch (result) {
      case Ok<FriendDuelDto>(:final value):
        ref.invalidate(friendDuelsProvider(widget.groupId));
        Navigator.of(context).pop(value);
      case Err<FriendDuelDto>(:final error):
        setState(() {
          _sending = false;
          _error = friendDuelErrorMessage(error);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool canSubmit = !_sending && _name.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text(_title, key: Key('createDuel.title'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const Key('createDuel.nameField'),
              controller: _name,
              enabled: !_sending,
              maxLength: friendDuelNameMaxLength,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: _nameLabel,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              _sizeLabel,
              style: context.text.titleSmall?.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final int size in friendDuelSizes)
                  ChoiceChip(
                    key: Key('createDuel.size.$size'),
                    label: Text('$size'),
                    selected: size == _size,
                    onSelected: _sending
                        ? null
                        : (_) => setState(() => _size = size),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              _hint,
              style: context.text.bodyMedium?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Text(
                  _error!,
                  key: const Key('createDuel.error'),
                  style: TextStyle(color: tokens.errorText),
                ),
              ),
            FilledButton(
              key: const Key('createDuel.submit'),
              onPressed: canSubmit ? _submit : null,
              child: _sending
                  ? SizedBox(
                      width: AppSizes.progressSm,
                      height: AppSizes.progressSm,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.onPrimary,
                      ),
                    )
                  : const Text(_submitLabel),
            ),
          ],
        ),
      ),
    );
  }
}
