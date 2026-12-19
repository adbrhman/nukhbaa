/// One team of a team room: its players, and what the reader may do to it:
/// the leader adds and removes, a player leaves. The server decides again.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/design/app_radius.dart';
import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../../core/error/error_presenter.dart';
import '../groups/groups_providers.dart';
import '../h2h/widgets/h2h_parts.dart' show h2hNameOf;
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

/// Whether [me] plays for [team]: its leader, or a seated player whose team
/// it is.
bool friendDuelTeamIsMine(
  FriendDuelTeamDto team,
  List<FriendDuelMemberDto> members,
  String? me,
) =>
    me != null &&
    (team.leaderId == me ||
        members.any((m) => m.userId == me && m.teamId == team.id));

// NKtmd11c
/// The card of [team] in the room [duel], for the reader [me].
class FriendDuelTeamCard extends ConsumerStatefulWidget {
  /// Creates the card.
  const FriendDuelTeamCard({
    required this.duel,
    required this.team,
    required this.members,
    required this.me,
    super.key,
  });

  /// The room.
  final FriendDuelDto duel;

  /// The team.
  final FriendDuelTeamDto team;

  /// Every seated player of the room.
  final List<FriendDuelMemberDto> members;

  /// The signed-in player, or null.
  final String? me;

  @override
  ConsumerState<FriendDuelTeamCard> createState() => _FriendDuelTeamCardState();
}

class _FriendDuelTeamCardState extends ConsumerState<FriendDuelTeamCard> {
  bool _busy = false;

  Future<bool> _confirm(String title, String action) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        actions: <Widget>[
          TextButton(
            key: const Key('duel.confirm.back'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            key: const Key('duel.confirm.ok'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return yes ?? false;
  }

  /// Sends [call], says what came of it and reads the room again. [words]
  /// replaces the message of a refusal whose usual words mean the reader.
  Future<void> _run(
    Future<Result<bool>> Function() call,
    String done, {
    Map<String, String> words = const <String, String>{},
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final Result<bool> result = await call();
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (result) {
          Ok<bool>(:final value) => value ? done : 'لم يتم. أعد المحاولة.',
          Err<bool>(:final error) =>
            words[error.code] ?? friendDuelErrorMessage(error),
        }),
      ),
    );
    final FriendDuelDto duel = widget.duel;
    ref.invalidate(
      friendDuelProvider((groupId: duel.groupId, duelId: duel.id)),
    );
    ref.invalidate(friendDuelsProvider(duel.groupId));
  }

  Future<void> _add() async {
    final FriendDuelDto duel = widget.duel;
    final String? userId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PlayerPicker(
        groupId: duel.groupId,
        // The seated, and the organizer, who leads a team of his own.
        taken: <String>{
          duel.creatorId,
          for (final FriendDuelMemberDto m in widget.members) m.userId,
        },
      ),
    );
    if (userId == null || !mounted) return;
    await _run(
      () => ref
          .read(friendDuelsApiProvider)
          .addTeamMember(duel.groupId, duel.id, widget.team.id, userId: userId),
      'أُضيف اللاعب.',
      words: const <String, String>{
        'friend_duel.already_member': 'هذا اللاعب في فريق بالغرفة.',
      },
    );
  }

  Future<void> _remove(String userId, {required bool self}) async {
    final bool yes = await _confirm(
      self ? 'مغادرة الفريق؟' : 'إزالة اللاعب من الفريق؟',
      self ? 'غادر' : 'أزل',
    );
    if (!yes || !mounted) return;
    final FriendDuelDto duel = widget.duel;
    await _run(
      () => ref
          .read(friendDuelsApiProvider)
          .removeTeamMember(duel.groupId, duel.id, widget.team.id, userId),
      self ? 'غادرت الفريق.' : 'أُزيل اللاعب.',
      words: self
          ? const <String, String>{}
          : const <String, String>{
              'friend_duel.not_member': 'هذا اللاعب ليس في الفريق.',
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final FriendDuelDto duel = widget.duel;
    final FriendDuelTeamDto team = widget.team;
    final String? me = widget.me;
    final int teamSize = duel.teamSize ?? 0;
    final List<FriendDuelMemberDto> players = <FriendDuelMemberDto>[
      for (final FriendDuelMemberDto m in widget.members)
        if (m.teamId == team.id) m,
    ];
    final bool gathering = duel.status == 'gathering' && !duel.suspended;
    final bool open =
        gathering || (duel.status == 'awaiting_approval' && !duel.suspended);
    final bool leads = me == team.leaderId;
    final bool mayLeave = open && !leads && players.any((m) => m.userId == me);
    final bool mine = friendDuelTeamIsMine(team, widget.members, me);
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      // The reader's own team is framed and named, like the reader's own duel
      // on the league's day board.
      padding: mine ? const EdgeInsets.all(AppSpacing.md) : null,
      decoration: mine
          ? BoxDecoration(
              borderRadius: AppRadius.brCard,
              border: Border.all(color: t.primaryText, width: 2),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (mine)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                'فريقك',
                key: Key('duel.team.${team.id}.mine'),
                style: context.text.labelMedium?.copyWith(
                  color: t.primaryText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          Text(
            team.name,
            style: context.text.titleSmall?.copyWith(
              color: t.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            'اللاعبون: ${players.length} من $teamSize',
            style: context.text.bodyMedium?.copyWith(color: t.textSecondary),
          ),
          for (final FriendDuelMemberDto m in players)
            Padding(
              key: Key('duel.member.${m.userId}'),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _memberLine(
                        h2hNameOf(m.displayName),
                        leader: m.userId == team.leaderId,
                        creator: m.isCreator,
                      ),
                      style: context.text.bodyMedium?.copyWith(
                        color: t.textPrimary,
                      ),
                    ),
                  ),
                  if (open && leads && m.userId != team.leaderId)
                    // NKdfx01a: words, not an icon; a cached web icon
                    // font may lack a new glyph.
                    TextButton(
                      key: Key('duel.team.remove.${m.userId}'),
                      onPressed: _busy
                          ? null
                          : () => _remove(m.userId, self: false),
                      child: const Text('أزل'),
                    ),
                ],
              ),
            ),
          if (gathering && leads && players.length < teamSize)
            OutlinedButton(
              key: const Key('duel.team.add'),
              onPressed: _busy ? null : _add,
              child: const Text('أضف لاعبًا'),
            ),
          if (mayLeave)
            OutlinedButton(
              key: const Key('duel.team.leave'),
              onPressed: _busy ? null : () => _remove(me!, self: true),
              child: const Text('غادر الفريق'),
            ),
        ],
      ),
    );
  }
}

/// The league's members with no seat in the room; pops the one tapped.
class _PlayerPicker extends ConsumerWidget {
  const _PlayerPicker({required this.groupId, required this.taken});

  final String groupId;
  final Set<String> taken;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget note(String text) => Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Text(text, textAlign: TextAlign.center),
    );
    return ref
        .watch(groupMembersProvider(groupId))
        .when(
          loading: () => const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(heightFactor: 1, child: CircularProgressIndicator()),
          ),
          error: (error, stackTrace) =>
              note(friendDuelErrorMessage(ErrorPresenter.asAppError(error))),
          data: (data) {
            final List<GroupMembershipDto> free = <GroupMembershipDto>[
              for (final GroupMembershipDto m in data.members)
                if (!taken.contains(m.userId)) m,
            ];
            if (free.isEmpty) {
              return note(
                'لا يوجد في الشلة لاعب متاح للإضافة. ادعُ أصدقاءك إلى الشلة أولاً.',
              );
            }
            return ListView.builder(
              shrinkWrap: true,
              itemCount: free.length,
              itemBuilder: (context, i) => ListTile(
                key: Key('duel.pick.${free[i].userId}'),
                title: Text(h2hNameOf(free[i].displayName)),
                onTap: () => Navigator.of(context).pop(free[i].userId),
              ),
            );
          },
        );
  }
}

/// A member's name with their roles in one bracket: `سليمان (المدرب · صاحب
/// الغرفة)`, never two brackets in a row.
String _memberLine(String name, {required bool leader, required bool creator}) {
  final List<String> roles = <String>[
    if (leader) 'المدرب',
    if (creator) 'صاحب الغرفة',
  ];
  return roles.isEmpty ? name : '$name (${roles.join(' · ')})';
}
