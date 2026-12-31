library;

import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/analytics/screen_views.dart';
import '../../core/design/app_sizes.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../../core/ui/app_card.dart';
import '../../core/ui/app_motion_widgets.dart';
import '../../l10n/app_localizations.dart';
import 'group_system_options.dart';
import 'groups_providers.dart';
import 'league_invite_sheet.dart';

/// A name-only form that creates a new private group owned by the caller,
/// then surfaces the server-generated invite code so it can be shared.
class CreateGroupScreen extends ConsumerStatefulWidget implements NamedScreen {
  @override
  String get screenName => ScreenNames.groupCreate;

  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

/// The system chooser of the creation form: one chip per system. A system
/// whose ranking is not built yet shows "soon" and cannot be chosen, so no
/// group is created with a ranking it does not have.
class _GroupSystemPicker extends StatelessWidget {
  const _GroupSystemPicker({
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final String selected;
  final bool enabled;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final GroupSystemOption? chosen = groupSystemOption(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'نظام الشلة',
          key: const Key('createGroup.systemTitle'),
          style: TextStyle(
            color: tokens.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        // Two equal chips to a row: with four systems the last one no longer
        // drops alone onto a second row. The width is floored so the pair
        // never overshoots the row by a rounding error.
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final double width = ((box.maxWidth - AppSpacing.sm) / 2)
                .floorToDouble();
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (final GroupSystemOption option in groupSystemOptions)
                  SizedBox(
                    width: width,
                    child: ChoiceChip(
                      key: Key('createGroup.system.${option.token}'),
                      label: Center(
                        child: Text(
                          option.available
                              ? option.label
                              : '${option.label} · قريباً',
                        ),
                      ),
                      selected: option.token == selected,
                      onSelected: enabled && option.available
                          ? (bool _) => onSelected(option.token)
                          : null,
                    ),
                  ),
              ],
            );
          },
        ),
        if (chosen != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            chosen.hint,
            key: const Key('createGroup.systemHint'),
            style: TextStyle(color: tokens.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final TextEditingController _nameController = TextEditingController();

  /// The system the new group competes in: monthly until another is chosen.
  String _system = GroupDto.defaultSystem;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _copyInviteCode(String code) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.inviteCodeCopiedMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<GroupDto>? state = ref.watch(
      createGroupControllerProvider,
    );
    final bool inFlight = state is AsyncLoading<GroupDto>;
    final AppTokens tokens = context.tokens;

    if (state is AsyncData<GroupDto>) {
      final GroupDto group = state.value;
      final String? systemLabel = groupSystemLabel(group.system);
      return Scaffold(
        appBar: AppBar(title: Text(l10n.groupCreatedTitle)),
        // Scrolls: with the share button, large text no longer fits a
        // small phone.
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                group.name,
                key: const Key('createGroup.successName'),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              if (systemLabel != null) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'النظام: $systemLabel',
                  key: const Key('createGroup.successSystem'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.textSecondary),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.groupInviteCodeHint,
                textAlign: TextAlign.center,
                style: TextStyle(color: tokens.textSecondary),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        group.inviteCode,
                        key: const Key('createGroup.successCode'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: tokens.primaryText,
                              letterSpacing: 2,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppCopyButton(
                      key: const Key('createGroup.copyButton'),
                      color: tokens.primary,
                      tooltip: l10n.copyInviteCodeButton,
                      onCopy: () => _copyInviteCode(group.inviteCode),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              // The link, not only the code (audit M-11): WhatsApp and the
              // rest through the share sheet, or a player found by name.
              OutlinedButton.icon(
                key: const Key('createGroup.shareButton'),
                onPressed: () =>
                    unawaited(showLeagueInviteSheet(context, group)),
                icon: const Icon(Icons.share_rounded),
                label: const Text('شارك رابط الدعوة'),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton(
                key: const Key('createGroup.doneButton'),
                onPressed: () => Navigator.of(context).pop(group),
                child: Text(l10n.doneButton),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.createGroupTitle, key: const Key('createGroup.title')),
      ),
      // Scrolls: with the system chooser, large text no longer fits a small
      // phone.
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const Key('createGroup.nameField'),
              controller: _nameController,
              decoration: InputDecoration(
                labelText: l10n.groupNameLabel,
                border: const OutlineInputBorder(),
              ),
              enabled: !inFlight,
            ),
            const SizedBox(height: AppSpacing.lg),
            _GroupSystemPicker(
              selected: _system,
              enabled: !inFlight,
              onSelected: (String token) => setState(() => _system = token),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (state is AsyncError<GroupDto>)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Text(
                  ErrorPresenter.messageOf(state.error),
                  key: const Key('createGroup.error'),
                  style: TextStyle(color: tokens.errorText),
                ),
              ),
            FilledButton(
              key: const Key('createGroup.submit'),
              onPressed: inFlight
                  ? null
                  : () {
                      final name = _nameController.text.trim();
                      if (name.isEmpty) return;
                      ref
                          .read(createGroupControllerProvider.notifier)
                          .create(name, system: _system);
                    },
              child: inFlight
                  ? SizedBox(
                      width: AppSizes.progressSm,
                      height: AppSizes.progressSm,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.onPrimary,
                      ),
                    )
                  : Text(l10n.createGroupButton),
            ),
          ],
        ),
      ),
    );
  }
}
