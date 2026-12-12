/// «الغرف» on the owners' page: every friend duel room of every league, the
/// newest first as the server sends them, with approve and reject for a room
/// that waits for the owner. The server answers these routes to an owner seat
/// alone and checks every decision again.
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/error/error_presenter.dart';
import '../../../../core/providers.dart';
import '../../../friend_duels/friend_duel_texts.dart';
import '../../widgets/admin_ui_kit.dart';

// NKfdl28a
/// The typed client of the owners' friend duel routes.
final Provider<OwnerFriendDuelsApi> ownerFriendDuelsApiProvider =
    Provider<OwnerFriendDuelsApi>(
      (ref) => OwnerFriendDuelsApi(ref.watch(apiTransportProvider)),
    );

/// `GET /owner/friend-duels`.
final ownerFriendDuelsProvider =
    FutureProvider.autoDispose<OwnerFriendDuelListDto>((ref) async {
      return switch (await ref.watch(ownerFriendDuelsApiProvider).list()) {
        Ok<OwnerFriendDuelListDto>(:final value) => value,
        Err<OwnerFriendDuelListDto>(:final error) => throw error,
      };
    }, retry: (_, _) => null);

/// The owners' tab of the friend duel rooms.
class OwnerFriendDuelsSection extends ConsumerStatefulWidget {
  /// Creates the section.
  const OwnerFriendDuelsSection({super.key});

  @override
  ConsumerState<OwnerFriendDuelsSection> createState() =>
      _OwnerFriendDuelsSectionState();
}

class _OwnerFriendDuelsSectionState
    extends ConsumerState<OwnerFriendDuelsSection> {
  bool _busy = false;

  Future<void> _decide(
    FriendDuelDto duel, {
    required String title,
    required String body,
    required String action,
    required String done,
    required Future<Result<bool>> Function(OwnerFriendDuelsApi api) call,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            key: const Key('owner.duels.confirm.back'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            key: const Key('owner.duels.confirm.ok'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || _busy) return;
    setState(() => _busy = true);
    final Result<bool> result = await call(
      ref.read(ownerFriendDuelsApiProvider),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (result) {
          Ok<bool>() => done,
          Err<bool>(:final error) => friendDuelErrorMessage(error),
        }),
      ),
    );
    // After a refusal too: the room may have changed meanwhile.
    ref.invalidate(ownerFriendDuelsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = context.tokens;
    final AsyncValue<OwnerFriendDuelListDto> state = ref.watch(
      ownerFriendDuelsProvider,
    );
    return RefreshIndicator(
      onRefresh: () => ref.refresh(ownerFriendDuelsProvider.future),
      child: ListView(
        key: const Key('owner.duels.list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        children: <Widget>[
          const AdminSectionHeader(
            title: 'غرف التحدّي',
            subtitle: 'كل الغرف، الأحدث أولاً. المكتملة تنتظر موافقتك.',
          ),
          ...switch (state) {
            AsyncData<OwnerFriendDuelListDto>(:final value)
                when value.duels.isEmpty =>
              <Widget>[
                Text(
                  friendDuelsEmpty,
                  key: const Key('owner.duels.empty'),
                  style: TextStyle(color: t.textSecondary),
                ),
              ],
            AsyncData<OwnerFriendDuelListDto>(:final value) => <Widget>[
              for (final OwnerFriendDuelDto room in value.duels) _card(room),
            ],
            AsyncError<OwnerFriendDuelListDto>(:final error) => <Widget>[
              Text(
                friendDuelErrorMessage(ErrorPresenter.asAppError(error)),
                key: const Key('owner.duels.error'),
                style: TextStyle(color: t.errorText),
              ),
              TextButton(
                key: const Key('owner.duels.retry'),
                onPressed: () => ref.invalidate(ownerFriendDuelsProvider),
                child: const Text('إعادة المحاولة'),
              ),
            ],
            _ => <Widget>[const Center(child: CircularProgressIndicator())],
          },
        ],
      ),
    );
  }

  // NKfdl28b: suspend, resume and delete. The server decides what each room
  // allows and checks again; these only offer the buttons.
  List<Widget> _moderation(FriendDuelDto duel) {
    final bool suspended = duel.suspended;
    final bool open = const <String>{
      'gathering',
      'awaiting_approval',
      'running',
      'final',
    }.contains(duel.status);
    return <Widget>[
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: <Widget>[
          if (open && !suspended)
            OutlinedButton(
              key: Key('owner.duels.suspend.${duel.id}'),
              onPressed: _busy
                  ? null
                  : () => _decide(
                      duel,
                      title: 'تعليق الغرفة؟',
                      body:
                          'تتوقف «${duel.name}» حتى تستأنفها، '
                          'ولا تُحتسب جولات التعليق.',
                      action: 'علّق',
                      done: 'عُلّقت الغرفة.',
                      call: (api) => api.suspend(duel.id),
                    ),
              child: const Text('تعليق'),
            ),
          if (suspended)
            OutlinedButton(
              key: Key('owner.duels.resume.${duel.id}'),
              onPressed: _busy
                  ? null
                  : () => _decide(
                      duel,
                      title: 'استئناف الغرفة؟',
                      body: 'تستأنف «${duel.name}» من الجولة التالية.',
                      action: 'استأنف',
                      done: 'استُؤنفت الغرفة.',
                      call: (api) => api.resume(duel.id),
                    ),
              child: const Text('استئناف'),
            ),
          TextButton(
            key: Key('owner.duels.delete.${duel.id}'),
            onPressed: _busy
                ? null
                : () => _decide(
                    duel,
                    title: 'حذف الغرفة؟',
                    body: 'تُخفى «${duel.name}» نهائيًا ولا يمكن التراجع.',
                    action: 'احذف',
                    done: 'حُذفت الغرفة.',
                    call: (api) => api.delete(duel.id),
                  ),
            child: Text(
              'حذف',
              style: TextStyle(color: context.tokens.errorText),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _card(OwnerFriendDuelDto room) {
    final AppTokens t = context.tokens;
    final FriendDuelDto duel = room.duel;
    final bool deleted = room.deletedAt != null;
    final bool waiting =
        !deleted && !duel.suspended && duel.status == 'awaiting_approval';
    return Card(
      key: Key('owner.duels.room.${duel.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              duel.name,
              style: context.text.titleSmall?.copyWith(
                color: t.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              <String>[
                if (deleted)
                  'محذوفة'
                else
                  friendDuelStatusLabel(duel.status, suspended: duel.suspended),
                friendDuelSeatsLabel(duel.memberCount, duel.size),
                'دوري ${room.groupName}',
                'أنشأها ${duel.creatorName}',
              ].join(' · '),
              style: TextStyle(color: t.textSecondary),
            ),
            if (waiting) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  FilledButton(
                    key: Key('owner.duels.approve.${duel.id}'),
                    onPressed: _busy
                        ? null
                        : () => _decide(
                            duel,
                            title: 'الموافقة على الغرفة؟',
                            body: 'تبدأ «${duel.name}» بلاعبيها الحاليين.',
                            action: 'وافق',
                            done: 'وافقت على الغرفة.',
                            call: (api) => api.approve(duel.id),
                          ),
                    child: const Text('موافقة'),
                  ),
                  OutlinedButton(
                    key: Key('owner.duels.reject.${duel.id}'),
                    onPressed: _busy
                        ? null
                        : () => _decide(
                            duel,
                            title: 'رفض الغرفة؟',
                            body: 'تُرفض «${duel.name}» ولا رجعة في ذلك.',
                            action: 'ارفض',
                            done: 'رُفضت الغرفة.',
                            call: (api) => api.reject(duel.id),
                          ),
                    child: const Text('رفض'),
                  ),
                ],
              ),
            ],
            // NKfdl28b: suspend, resume and delete.
            if (!deleted) ..._moderation(duel),
          ],
        ),
      ),
    );
  }
}
