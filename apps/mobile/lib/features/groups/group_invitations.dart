/// Invitations to a friends' league (migration 0097), from the invited
/// player's side: who invited, to which league, and the answer. The inbox
/// row of a `group_invited` notification shows them with accept and
/// decline; accepting joins the league.
library;

import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/design/app_radius.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../core/providers.dart';
import 'group_system_options.dart';
import 'groups_providers.dart';

/// `GET /groups/invitations`: the caller's own invitations, newest first.
final myGroupInvitationsProvider =
    FutureProvider.autoDispose<GroupInvitationsDto>((ref) async {
      final GroupsApi api = ref.watch(groupsApiProvider);
      return switch (await api.myInvitations()) {
        Ok<GroupInvitationsDto>(:final value) => value,
        Err<GroupInvitationsDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// Under an inbox row about an invitation to [groupId]'s league: who
/// invited and to which league, then accept and decline while it waits, or
/// the answer once given.
class GroupInvitationActions extends ConsumerStatefulWidget {
  /// Creates the actions for the invitation to [groupId].
  const GroupInvitationActions({required this.groupId, super.key});

  /// The league the notification is about.
  final String? groupId;

  @override
  ConsumerState<GroupInvitationActions> createState() =>
      _GroupInvitationActionsState();
}

class _GroupInvitationActionsState
    extends ConsumerState<GroupInvitationActions> {
  bool _busy = false;

  Future<void> _answer(GroupInvitationDto invitation, bool accept) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    final GroupsApi api = ref.read(groupsApiProvider);
    setState(() => _busy = true);
    final Result<String> result = accept
        ? await api.acceptInvitation(invitation.id)
        : await api.declineInvitation(invitation.id);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Ok<String>():
        ref.invalidate(myGroupInvitationsProvider);
        if (accept) ref.invalidate(myGroupsProvider);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              accept
                  ? 'انضممت إلى شلة «${invitation.groupName}».'
                  : 'رفضت الدعوة.',
            ),
          ),
        );
      case Err<String>():
        messenger?.showSnackBar(
          const SnackBar(
            key: Key('groupInvite.error'),
            content: Text('تعذّر إرسال ردّك. حاول مرة أخرى.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final GroupInvitationDto? invitation = ref
        .watch(myGroupInvitationsProvider)
        .value
        ?.forGroup(widget.groupId);
    if (invitation == null) return const SizedBox.shrink();
    final String id = invitation.id;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '${invitation.inviterName} يدعوك إلى شلة «${invitation.groupName}».',
            key: Key('groupInvite.text.$id'),
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: AppFontSize.s13,
            ),
          ),
          if (groupSystemLabel(invitation.system)
              case final String systemLabel) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'النظام: $systemLabel',
              key: Key('groupInvite.system.$id'),
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: AppFontSize.s12,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          if (invitation.isPending)
            Row(
              children: <Widget>[
                FilledButton(
                  key: Key('groupInvite.accept.$id'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _busy
                      ? null
                      : () => unawaited(_answer(invitation, true)),
                  child: const Text('قبول'),
                ),
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton(
                  key: Key('groupInvite.decline.$id'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _busy
                      ? null
                      : () => unawaited(_answer(invitation, false)),
                  child: const Text('رفض'),
                ),
              ],
            )
          else
            Text(
              invitation.status == 'accepted'
                  ? 'انضممت إلى الشلة.'
                  : 'رفضت الدعوة.',
              key: Key('groupInvite.answer.$id'),
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: AppFontSize.s12,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}

/// The invitations waiting for an answer, as the «أصدقائي» tab shows them at
/// its top (NKfrc01): one card per pending invitation, with the design's
/// words and the same accept and decline as the inbox row. The inbox keeps
/// its own copy under its notification; this one reaches the player
/// wherever they are in the tab.
class GroupInvitationsCards extends ConsumerStatefulWidget {
  /// Creates the cards of the caller's own pending invitations.
  const GroupInvitationsCards({required this.keyPrefix, super.key});

  /// The widget-test key namespace of the surface showing the cards.
  final String keyPrefix;

  @override
  ConsumerState<GroupInvitationsCards> createState() =>
      _GroupInvitationsCardsState();
}

class _GroupInvitationsCardsState extends ConsumerState<GroupInvitationsCards> {
  bool _busy = false;

  Future<void> _answer(GroupInvitationDto invitation, bool accept) async {
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    final GroupsApi api = ref.read(groupsApiProvider);
    setState(() => _busy = true);
    final Result<String> result = accept
        ? await api.acceptInvitation(invitation.id)
        : await api.declineInvitation(invitation.id);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Ok<String>():
        ref.invalidate(myGroupInvitationsProvider);
        if (accept) ref.invalidate(myGroupsProvider);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              accept
                  ? 'انضممت إلى شلة «${invitation.groupName}».'
                  : 'رفضت الدعوة.',
            ),
          ),
        );
      case Err<String>():
        messenger?.showSnackBar(
          const SnackBar(content: Text('تعذّر إرسال ردّك. حاول مرة أخرى.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String k = widget.keyPrefix;
    final List<GroupInvitationDto> pending = <GroupInvitationDto>[
      for (final GroupInvitationDto invitation
          in ref.watch(myGroupInvitationsProvider).value?.invitations ??
              const <GroupInvitationDto>[])
        if (invitation.isPending) invitation,
    ];
    if (pending.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final GroupInvitationDto invitation in pending)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Container(
                key: Key('$k.invitation.${invitation.id}'),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: AppRadius.brCard,
                  border: Border.all(color: tokens.primaryText),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'دعوة إلى شلة «${invitation.groupName}»',
                      key: Key('$k.invitation.${invitation.id}.title'),
                      style: context.text.titleSmall?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Builder(
                      builder: (context) {
                        final String? systemLabel = groupSystemLabel(
                          invitation.system,
                        );
                        return Text(
                          systemLabel == null
                              ? 'دعاك ${invitation.inviterName}'
                              : 'دعاك ${invitation.inviterName}'
                                    ' · النظام: $systemLabel',
                          key: Key('$k.invitation.${invitation.id}.inviter'),
                          style: context.text.bodySmall?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton(
                            key: Key('$k.invitation.${invitation.id}.accept'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: _busy
                                ? null
                                : () => unawaited(_answer(invitation, true)),
                            child: const Text('قبول'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: OutlinedButton(
                            key: Key('$k.invitation.${invitation.id}.decline'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: _busy
                                ? null
                                : () => unawaited(_answer(invitation, false)),
                            child: const Text('رفض'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
