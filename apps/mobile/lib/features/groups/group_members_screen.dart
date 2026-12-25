/// A friends' league's members, and the ways out of it (audit M-26, batch
/// 141): the owner removes a member or deletes the league, a member leaves.
/// Every gate is the server's; this screen only asks before acting and
/// says what happened.
library;

import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/analytics/screen_views.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/design/app_typography.dart';
import '../../core/error/error_presenter.dart';
import '../../core/providers.dart';
import '../auth/session_controller.dart';
import '../auth/session_state.dart';
import '../competition/widgets/async_list_view.dart';
import '../moderation/blocked_players.dart';
import '../moderation/group_report.dart';
import '../moderation/player_menu_button.dart';
import 'group_system_options.dart';
import 'groups_providers.dart';
import 'league_invite_sheet.dart';

/// The members of [group]; [isOwner] is the viewer's own role in it.
class GroupMembersScreen extends ConsumerStatefulWidget implements NamedScreen {
  @override
  String get screenName => ScreenNames.groups;

  /// Creates the screen.
  const GroupMembersScreen({
    required this.group,
    required this.isOwner,
    super.key,
  });

  /// The league.
  final GroupDto group;

  /// Whether the viewer owns it.
  final bool isOwner;

  @override
  ConsumerState<GroupMembersScreen> createState() => _GroupMembersScreenState();
}

class _GroupMembersScreenState extends ConsumerState<GroupMembersScreen> {
  bool _busy = false;

  Future<bool> _confirm(String title, String body, String action) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            key: const Key('groupMembers.confirm.cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const Key('groupMembers.confirm.ok'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return yes ?? false;
  }

  /// Runs [call]; on success says [done] and refreshes the league lists,
  /// leaving the screen when [leave]; on failure says why.
  Future<void> _run(
    Future<Result<bool>> Function(GroupsApi api) call, {
    required String done,
    required bool leave,
  }) async {
    setState(() => _busy = true);
    final Result<bool> result = await call(ref.read(groupsApiProvider));
    if (!mounted) return;
    setState(() => _busy = false);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    switch (result) {
      case Ok<bool>():
        ref.invalidate(myGroupsProvider);
        ref.invalidate(groupMembersProvider(widget.group.id));
        messenger.showSnackBar(SnackBar(content: Text(done)));
        if (leave) Navigator.of(context).pop(true);
      case Err<bool>(:final error):
        messenger.showSnackBar(
          SnackBar(content: Text(ErrorPresenter.message(error))),
        );
    }
  }

  Future<void> _remove(GroupMembershipDto member) async {
    final String name = member.displayName ?? 'هذا العضو';
    if (!await _confirm(
      'إخراج $name؟',
      'سيخرج من الشلة ولن يظهر في ترتيبها. يستطيع الانضمام مجدداً إن بقي '
          'معه الرمز، فغيّر الرمز إن لم ترد ذلك.',
      'أخرِجه',
    )) {
      return;
    }
    await _run(
      (api) => api.removeMember(widget.group.id, member.userId),
      done: 'أُخرج $name من الشلة.',
      leave: false,
    );
  }

  Future<void> _leave() async {
    if (!await _confirm(
      'مغادرة «${widget.group.name}»؟',
      'لن يظهر اسمك في ترتيب الشلة ولا تصلك إشعاراتها. نقاطك في المسابقة '
          'لا تتغير.',
      'غادِر',
    )) {
      return;
    }
    await _run(
      (api) => api.leaveGroup(widget.group.id),
      done: 'غادرت «${widget.group.name}».',
      leave: true,
    );
  }

  Future<void> _delete() async {
    if (!await _confirm(
      'حذف «${widget.group.name}»؟',
      'تُحذف الشلة لكل أعضائها ولا يمكن التراجع. نقاط الأعضاء في المسابقة '
          'لا تتغير.',
      'احذفه',
    )) {
      return;
    }
    await _run(
      (api) => api.deleteGroup(widget.group.id),
      done: 'حُذف «${widget.group.name}».',
      leave: true,
    );
  }

  // NKsqd10g
  /// تغيير نظام الشلة (قرار أ): المالك وحده.
  /// مصير «مواجهات» لا رجعة منه (خدمياً
  /// مالكية `group.system_locked`) ويبدأ من اليوم التالي، وتلزم ستة أعضاء
  /// على الأقل (`group.duels_needs_six`). اللوحة تُطلب من جديد لأنها تقرأ
  /// `myGroupsProvider` الذي يبطله كل حكم ناجح.
  Future<void> _changeSystem(String system) async {
    final GroupSystemOption? option = groupSystemOption(system);
    if (option == null) return;
    final bool toDuels = system == duelsGroupSystem;
    // NKfrc01: the design's own confirmation words, in place of the
    // broken text this dialog carried.
    if (!await _confirm(
      'تغيير النظام إلى «${option.label}»',
      toDuels
          ? 'تتحول الشلة إلى «مواجهة يومية»، وتبدأ من اليوم التالي. '
                'لا تتغير نقاط أي عضو. لا يمكن الرجوع إلى نظام آخر، '
                'ويلزم 6 أعضاء على الأقل.'
          : 'يتغير ترتيب الشلة من الآن، ولا تتغير نقاط أي عضو.',
      'غيّر النظام',
    )) {
      return;
    }
    setState(() => _busy = true);
    final Result<GroupDto> result = await ref
        .read(groupsApiProvider)
        .changeSystem(widget.group.id, system);
    if (!mounted) return;
    setState(() => _busy = false);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    switch (result) {
      case Ok<GroupDto>():
        ref.invalidate(myGroupsProvider);
        messenger.showSnackBar(
          SnackBar(
            content: Text('نظام «${widget.group.name}»: ${option.label}.'),
          ),
        );
      case Err<GroupDto>(:final error):
        messenger.showSnackBar(
          SnackBar(content: Text(ErrorPresenter.message(error))),
        );
    }
  }

  /// قائمة النظامات للمالك: النظام الحالي مستثنى من القائمة، والخروج من
  /// «مواجهات» ممنوع خدمياً، فلا يعرض المسبب أي خيار لشلة نظامها
  /// `duels` (الخادم يرفض `group.system_locked`).
  List<GroupSystemOption> get _changeableSystems => groupSystemOptions
      .where(
        (o) =>
            o.token != widget.group.system &&
            (widget.group.system != duelsGroupSystem),
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Map<String, String> blockedPlayers = ref.watch(
      blockedPlayersProvider,
    );
    final SessionState? session = ref.watch(sessionControllerProvider).value;
    final String? myId = session is SessionAuthenticated
        ? session.user.userId
        : null;
    final AsyncValue<GroupMembersDto> members = ref.watch(
      groupMembersProvider(widget.group.id),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'أعضاء «${widget.group.name}»',
          key: const Key('groupMembers.title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('groupMembers.invite'),
            tooltip: 'ادعُ',
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: () =>
                unawaited(showLeagueInviteSheet(context, widget.group)),
          ),
          // NKsqd10g
          if (widget.isOwner &&
              widget.group.system != duelsGroupSystem &&
              _changeableSystems.isNotEmpty)
            IconButton(
              key: const Key('groupMembers.system'),
              tooltip: 'نظام الشلة',
              icon: const Icon(Icons.swap_horiz_rounded),
              onPressed: () => unawaited(
                showDialog<void>(
                  context: context,
                  builder: (dialogContext) => SimpleDialog(
                    title: const Text('نظام الشلة'),
                    children: <Widget>[
                      for (final GroupSystemOption o in _changeableSystems)
                        SimpleDialogOption(
                          key: Key('groupMembers.system.${o.token}'),
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            unawaited(_changeSystem(o.token));
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                o.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                o.hint,
                                style: TextStyle(
                                  // NKsqd10i
                                  fontSize: AppFontSize.s12,
                                  color: Theme.of(
                                    dialogContext,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          // Google Play's user-generated-content policy (script 253, F5):
          // a member can report the league's name; its owner chose it.
          if (!widget.isOwner)
            IconButton(
              key: const Key('groupMembers.report'),
              tooltip: 'الإبلاغ عن اسم الشلة',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => unawaited(
                showGroupReport(
                  context,
                  groupName: widget.group.name,
                  groupId: widget.group.id,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: AsyncListView<GroupMembershipDto>(
              value: members.whenData((dto) => dto.members),
              emptyMessage: 'لا أعضاء في هذه الشلة.',
              onRetry: () =>
                  ref.invalidate(groupMembersProvider(widget.group.id)),
              itemBuilder: (context, member) {
                final bool owner = member.role == 'owner';
                final String? memberName = member.displayName;
                final bool hasMenu =
                    memberName != null && member.userId != myId;
                final bool canRemove = widget.isOwner && !owner;
                return ListTile(
                  key: Key('groupMembers.item.${member.userId}'),
                  leading: Icon(
                    owner
                        ? Icons.workspace_premium_rounded
                        : Icons.person_outline_rounded,
                    color: owner ? tokens.primary : tokens.textSecondary,
                  ),
                  title: Text(
                    memberName != null &&
                            blockedPlayers.containsKey(blockKeyOf(memberName))
                        ? blockedPlayerLabel
                        : (memberName ?? 'عضو'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: owner ? const Text('المالك') : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (memberName != null && member.userId != myId)
                        PlayerMenuButton(
                          displayName: memberName,
                          participantId: member.userId,
                          exportByUserId: true,
                          shownName:
                              blockedPlayers.containsKey(blockKeyOf(memberName))
                              ? blockedPlayerLabel
                              : memberName,
                          onRemoveFromLeague: canRemove && !_busy
                              ? () {
                                  if (mounted) unawaited(_remove(member));
                                }
                              : null,
                        ),
                      // NKscr21: removal lives in the menu; a member with
                      // no name has no menu and keeps the button.
                      if (canRemove && !hasMenu)
                        IconButton(
                          key: Key('groupMembers.remove.${member.userId}'),
                          tooltip: 'أخرِجه من الشلة',
                          icon: Icon(
                            Icons.person_remove_alt_1_rounded,
                            color: tokens.error,
                          ),
                          onPressed: _busy
                              ? null
                              : () => unawaited(_remove(member)),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: widget.isOwner
                  ? OutlinedButton.icon(
                      key: const Key('groupMembers.delete'),
                      onPressed: _busy ? null : () => unawaited(_delete()),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: tokens.error,
                      ),
                      label: Text(
                        'حذف الشلة',
                        style: TextStyle(color: tokens.errorText),
                      ),
                    )
                  : OutlinedButton.icon(
                      key: const Key('groupMembers.leave'),
                      onPressed: _busy ? null : () => unawaited(_leave()),
                      icon: Icon(Icons.logout_rounded, color: tokens.error),
                      label: Text(
                        'مغادرة الشلة',
                        style: TextStyle(color: tokens.errorText),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
