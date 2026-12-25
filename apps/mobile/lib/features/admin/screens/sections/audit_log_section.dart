library;

import 'package:contracts/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/app_spacing.dart';
import '../../../../core/design/app_tokens.dart';
import '../../../../core/format/timestamps.dart';
import '../../../../core/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../auth/session_controller.dart';
import '../../../auth/session_state.dart';
import '../../../competition/widgets/async_list_view.dart';
import '../../admin_providers.dart';
import '../../audit_action_labels.dart';
import 'hidden_accounts_section.dart' show isOwnerAdminSession;
import 'owner_admins_section.dart' show ownerAdminsProvider;

class AuditLogSection extends ConsumerWidget {
  const AuditLogSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AsyncValue<AuditLogDto> log = ref.watch(auditLogProvider);
    // NKadm09c_01: who did it. The names come from the admins' list, which
    // the server gives an owner seat alone, so no one else asks for it. A
    // list that did not load leaves the short id, never a blocked log.
    final SessionState? session = ref.watch(sessionControllerProvider).value;
    final String? me = session is SessionAuthenticated
        ? session.user.userId
        : null;
    final Map<String, String> names = <String, String>{
      if (isOwnerAdminSession(session))
        for (final OwnerAdminDto admin
            in ref.watch(ownerAdminsProvider).value?.admins ??
                const <OwnerAdminDto>[])
          admin.id: admin.displayName,
    };
    return AsyncListView<AuditEntryDto>(
      value: log.whenData((dto) => dto.entries),
      emptyMessage: l10n.adminAuditLogEmpty,
      onRetry: () => ref.invalidate(auditLogProvider),
      itemBuilder: (context, entry) {
        final AppTokens tokens = context.tokens;
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xs,
          ),
          child: AppCard(
            key: Key('admin.audit.item.${entry.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  auditLogActionLabel(entry.action),
                  key: Key('admin.audit.action.${entry.id}'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'من: ${_actorLabel(entry.actorId, me, names)}',
                  key: Key('admin.audit.actor.${entry.id}'),
                  style: TextStyle(color: tokens.textPrimary),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _detailLine(entry),
                  key: Key('admin.audit.detail.${entry.id}'),
                  style: TextStyle(color: tokens.textSecondary),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  formatTimestamp(context, entry.occurredAt),
                  key: Key('admin.audit.occurredAt.${entry.id}'),
                  style: TextStyle(color: tokens.textMuted),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The viewer is «أنت»; else the admin's name; else a short handle.
String _actorLabel(String actorId, String? me, Map<String, String> names) {
  if (actorId == me) return 'أنت';
  final String name = names[actorId]?.trim() ?? '';
  return name.isEmpty ? 'مشرف ${_shortRef(actorId)}' : name;
}

/// The admin's reason first, then a short handle for the target.
///
/// `targetRef` is a bare UUID in almost every entry; 36 characters of hex
/// crowd out the reason text and tell a reader nothing. The first segment is
/// enough to match an entry against a row when someone is actually
/// investigating, so only that is shown.
String _detailLine(AuditEntryDto entry) {
  final String ref = _shortRef(entry.targetRef);
  final String? reason = entry.reason;
  return reason == null ? ref : '$reason — $ref';
}

String _shortRef(String targetRef) {
  final bool looksLikeUuid =
      targetRef.length == 36 && targetRef.split('-').length == 5;
  return looksLikeUuid ? '#${targetRef.substring(0, 8)}' : targetRef;
}
