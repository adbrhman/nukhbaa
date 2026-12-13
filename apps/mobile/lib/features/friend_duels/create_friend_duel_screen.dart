/// The form that opens a friend duel room in a league (docs/handoff/
/// friends-duels-plan.md, fdl26): a name and an even number of seats from 10
/// to 20. The server checks both again and decides who may create; a refusal
/// is shown here in words and the form stays as it was.
///
/// NKtmd11a head: a room of teams (the mode choice) takes the number of
/// teams and the players per team instead of the seats, and sends their
/// product as the size, as `CreateFriendDuelRequestDto` says.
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

// NKtmd11a labels
/// Above the choice between a single players' room and a room of teams.
const String _modeLabel = 'نوع الغرفة';

/// Above the choice of how many teams.
const String _teamCountLabel = 'عدد الفرق';

/// Above the choice of a team's players, its leader included.
const String _teamSizeLabel = 'حجم الفريق مع قائده';

/// What happens after a room of teams is made.
const String _teamsHint =
    'بعد الإنشاء يفتح كل قائد فريقه ويسمّيه ويضيف إليه لاعبين من أعضاء '
    'دوريك حتى يكتمل حجمه. آخر فريق محجوز لك. وحين تكتمل الفرق كلها '
    'يراجع مالك التطبيق الغرفة قبل أن تبدأ المواجهات.';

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
  // NKtmd11a state
  String _mode = FriendDuelDto.modeIndividual;
  int _teamCount = friendDuelTeamCounts.first;
  int _teamSize = friendDuelTeamSizes.first;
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
    // NKtmd11a submit
    final bool teams = _mode == FriendDuelDto.modeTeams;
    final Result<FriendDuelDto> result = await ref
        .read(friendDuelsApiProvider)
        .create(
          widget.groupId,
          name: name,
          size: teams ? _teamCount * _teamSize : _size,
          mode: _mode,
          teamSize: teams ? _teamSize : null,
        );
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

  // NKtmd11a choice
  /// A [label] above a row of number choices; picking one calls [onPick]
  /// inside a rebuild.
  List<Widget> _numberChoice({
    required String label,
    required String keyPrefix,
    required List<int> values,
    required int selected,
    required ValueChanged<int> onPick,
    required AppTokens tokens,
  }) {
    return <Widget>[
      Text(
        label,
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
          for (final int value in values)
            ChoiceChip(
              key: Key('$keyPrefix.$value'),
              label: Text('$value'),
              selected: value == selected,
              onSelected: _sending
                  ? null
                  : (_) => setState(() => onPick(value)),
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool canSubmit = !_sending && _name.text.trim().isNotEmpty;
    final bool teams = _mode == FriendDuelDto.modeTeams;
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
            // NKtmd11a form
            Text(
              _modeLabel,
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
                for (final String mode in friendDuelModes)
                  ChoiceChip(
                    key: Key('createDuel.mode.$mode'),
                    label: Text(friendDuelModeLabel(mode)),
                    selected: mode == _mode,
                    onSelected: _sending
                        ? null
                        : (_) => setState(() => _mode = mode),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (teams) ...<Widget>[
              ..._numberChoice(
                label: _teamCountLabel,
                keyPrefix: 'createDuel.teams',
                values: friendDuelTeamCounts,
                selected: _teamCount,
                onPick: (int value) => _teamCount = value,
                tokens: tokens,
              ),
              const SizedBox(height: AppSpacing.md),
              ..._numberChoice(
                label: _teamSizeLabel,
                keyPrefix: 'createDuel.teamSize',
                values: friendDuelTeamSizes,
                selected: _teamSize,
                onPick: (int value) => _teamSize = value,
                tokens: tokens,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                friendDuelTeamTotalLabel(_teamCount, _teamSize),
                key: const Key('createDuel.total'),
                style: context.text.bodyMedium?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ] else
              ..._numberChoice(
                label: _sizeLabel,
                keyPrefix: 'createDuel.size',
                values: friendDuelSizes,
                selected: _size,
                onPick: (int value) => _size = value,
                tokens: tokens,
              ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              teams ? _teamsHint : _hint,
              key: const Key('createDuel.hint'),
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
