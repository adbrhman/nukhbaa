/// The buttons of a room: join, leave and cancel. They are drawn by what the
/// room says of itself; the server decides and a refusal is said in words.
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/design/app_spacing.dart';
import '../auth/session_controller.dart';
import '../auth/session_state.dart';
import 'friend_duel_providers.dart';
import 'friend_duel_texts.dart';

// NKfdl27d
/// The actions of [duel] for the signed-in player.
class FriendDuelActions extends ConsumerStatefulWidget {
  /// Creates the actions.
  const FriendDuelActions({required this.duel, super.key});

  /// The room as last read.
  final FriendDuelDto duel;

  @override
  ConsumerState<FriendDuelActions> createState() => _FriendDuelActionsState();
}

class _FriendDuelActionsState extends ConsumerState<FriendDuelActions> {
  bool _busy = false;

  Future<bool> _confirm(String title, String body, String action) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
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

  Future<void> _run(
    Future<Result<Object?>> Function(FriendDuelsApi api) call,
    String done,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final Result<Object?> result = await call(ref.read(friendDuelsApiProvider));
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (result) {
          Ok<Object?>() => done,
          Err<Object?>(:final error) => friendDuelErrorMessage(error),
        }),
      ),
    );
    // After a refusal too: the room may have changed under the reader.
    final String groupId = widget.duel.groupId;
    ref.invalidate(
      friendDuelProvider((groupId: groupId, duelId: widget.duel.id)),
    );
    ref.invalidate(friendDuelsProvider(groupId));
  }

  @override
  Widget build(BuildContext context) {
    final FriendDuelDto duel = widget.duel;
    final bool gathering = duel.status == 'gathering';
    final bool open = gathering || duel.status == 'awaiting_approval';
    if (duel.suspended || !open) return const SizedBox.shrink();

    // NKtmd11b: a team is joined through its leader, and the organizer may
    // cancel before he is seated.
    final bool teams = duel.mode == FriendDuelDto.modeTeams;
    final bool join = !teams && !duel.isMember && gathering;
    String? me;
    if (duel.isMember || teams) {
      final SessionState? session = ref.watch(sessionControllerProvider).value;
      if (session is SessionAuthenticated) me = session.user.userId;
    }
    final bool cancel = me != null && me == duel.creatorId;
    final bool leave = !teams && me != null && me != duel.creatorId;
    if (!join && !cancel && !leave) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (join)
            FilledButton(
              key: const Key('duel.join'),
              onPressed: _busy
                  ? null
                  : () => _run(
                      (api) => api.join(duel.groupId, duel.id),
                      'انضممت إلى الغرفة.',
                    ),
              child: const Text('انضم إلى الغرفة'),
            ),
          if (leave)
            OutlinedButton(
              key: const Key('duel.leave'),
              onPressed: _busy
                  ? null
                  : () async {
                      final bool yes = await _confirm(
                        'مغادرة الغرفة؟',
                        'يُفرَّغ مقعدك، ولك أن تعود ما دام الانضمام مفتوحًا.',
                        'غادر',
                      );
                      if (!yes || !mounted) return;
                      await _run(
                        (api) => api.leave(duel.groupId, duel.id),
                        'غادرت الغرفة.',
                      );
                    },
              child: const Text('مغادرة الغرفة'),
            ),
          if (cancel)
            OutlinedButton(
              key: const Key('duel.cancel'),
              onPressed: _busy
                  ? null
                  : () async {
                      final bool yes = await _confirm(
                        'إلغاء الغرفة؟',
                        'تُلغى الغرفة على جميع أعضائها، ولا رجعة في ذلك.',
                        'ألغِ الغرفة',
                      );
                      if (!yes || !mounted) return;
                      await _run(
                        (api) => api.cancel(duel.groupId, duel.id),
                        'أُلغيت الغرفة.',
                      );
                    },
              child: const Text('إلغاء الغرفة'),
            ),
        ],
      ),
    );
  }
}
