/// A team room's teams and their players, and the button that opens the
/// reader's own team. The server decides who may; this only hides what it
/// would certainly refuse.
library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/design/app_spacing.dart';
import '../../core/design/app_tokens.dart';
import '../auth/session_controller.dart';
import '../auth/session_state.dart';
import '../h2h/widgets/h2h_parts.dart' show H2hSectionTitle;
import 'friend_duel_distribution_screen.dart';
import 'friend_duel_providers.dart';
import 'friend_duel_team_card.dart';
import 'friend_duel_texts.dart';
import 'friend_duel_ties_screen.dart';

// NKtmd11b
/// The teams of the team room [sheet].
class FriendDuelTeams extends ConsumerStatefulWidget {
  /// Creates the section.
  const FriendDuelTeams({required this.sheet, super.key});

  /// The room's page as last read.
  final FriendDuelSheetDto sheet;

  @override
  ConsumerState<FriendDuelTeams> createState() => _FriendDuelTeamsState();
}

class _FriendDuelTeamsState extends ConsumerState<FriendDuelTeams> {
  bool _busy = false;

  Future<void> _open() async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) => const _TeamNameDialog(),
    );
    if (name == null || !mounted || _busy) return;
    setState(() => _busy = true);
    final FriendDuelDto duel = widget.sheet.duel;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final Result<FriendDuelTeamDto> result = await ref
        .read(friendDuelsApiProvider)
        .openTeam(duel.groupId, duel.id, name: name);
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (result) {
          Ok<FriendDuelTeamDto>() => 'فُتح فريقك.',
          Err<FriendDuelTeamDto>(:final error) => friendDuelErrorMessage(error),
        }),
      ),
    );
    // After a refusal too: the room may have changed under the reader.
    ref.invalidate(
      friendDuelProvider((groupId: duel.groupId, duelId: duel.id)),
    );
    ref.invalidate(friendDuelsProvider(duel.groupId));
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final FriendDuelDto duel = widget.sheet.duel;
    final List<FriendDuelTeamDto> teams = widget.sheet.teams;
    final int teamSize = duel.teamSize ?? 0;
    final int wanted = teamSize > 0 ? duel.size ~/ teamSize : 0;
    final SessionState? session = ref.watch(sessionControllerProvider).value;
    final String? me = session is SessionAuthenticated
        ? session.user.userId
        : null;
    final bool mayOpen =
        me != null &&
        duel.status == 'gathering' &&
        !duel.suspended &&
        !duel.isMember &&
        teams.length < wanted &&
        !teams.any((team) => team.leaderId == me);
    // The last team is kept for the room's organizer.
    final bool reserved =
        mayOpen &&
        me != duel.creatorId &&
        !teams.any((team) => team.leaderId == duel.creatorId) &&
        teams.length >= wanted - 1;
    final TextStyle? soft = context.text.bodyMedium?.copyWith(
      color: t.textSecondary,
    );
    // The reader's own team first, the others in the server's order.
    final List<FriendDuelTeamDto> ordered = <FriendDuelTeamDto>[
      ...teams.where(
        (team) => friendDuelTeamIsMine(team, widget.sheet.members, me),
      ),
      ...teams.where(
        (team) => !friendDuelTeamIsMine(team, widget.sheet.members, me),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const H2hSectionTitle(text: 'الفرق'),
        const SizedBox(height: AppSpacing.sm),
        // NKscr05a: how many teams are open is useful while seats are left;
        // once every team is open the line says nothing and takes no room.
        if (wanted == 0 || teams.length < wanted)
          Text(
            'الفرق المفتوحة: ${teams.length} من $wanted',
            key: const Key('duel.teams.openCount'),
            style: soft,
          ),
        // NKtlg10g
        if (me == duel.creatorId &&
            duel.status == 'gathering' &&
            !duel.suspended) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          FilledButton.tonal(
            key: const Key('duel.team.distribute'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => FriendDuelDistributionScreen(
                  groupId: duel.groupId,
                  duelId: duel.id,
                ),
              ),
            ),
            child: const Text(friendDuelDistributionTitle),
          ),
        ],
        // NKtlg11
        if (const <String>[
          'running',
          'final',
          'finished',
        ].contains(duel.status)) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          FilledButton.tonal(
            key: const Key('duel.team.ties'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => FriendDuelTiesScreen(
                  groupId: duel.groupId,
                  duelId: duel.id,
                ),
              ),
            ),
            child: const Text(friendDuelTiesTitle),
          ),
        ],
        if (mayOpen && !reserved) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          FilledButton(
            key: const Key('duel.team.open'),
            onPressed: _busy ? null : _open,
            child: const Text('افتح فريقي'),
          ),
        ],
        if (reserved)
          Text(
            'آخر فريق محجوز لصاحب الغرفة.',
            key: const Key('duel.team.reserved'),
            style: soft,
          ),
        for (final FriendDuelTeamDto team in ordered)
          FriendDuelTeamCard(
            key: Key('duel.team.${team.id}'),
            duel: duel,
            team: team,
            members: widget.sheet.members,
            me: me,
          ),
      ],
    );
  }
}

/// Asks for the new team's name; pops it, or null.
class _TeamNameDialog extends StatefulWidget {
  const _TeamNameDialog();

  @override
  State<_TeamNameDialog> createState() => _TeamNameDialogState();
}

class _TeamNameDialogState extends State<_TeamNameDialog> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('اسم فريقك'),
    content: TextField(
      key: const Key('duel.team.name'),
      controller: _name,
      autofocus: true,
      maxLength: friendDuelTeamNameMaxLength,
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('تراجع'),
      ),
      FilledButton(
        key: const Key('duel.team.save'),
        onPressed: () {
          final String name = _name.text.trim();
          if (name.isNotEmpty) Navigator.of(context).pop(name);
        },
        child: const Text('افتح الفريق'),
      ),
    ],
  );
}
