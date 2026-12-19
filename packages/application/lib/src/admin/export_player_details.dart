import 'package:application/src/admin/audit_recorder.dart';
import 'package:application/src/admin/ports/player_export_source.dart';
import 'package:application/src/admin/ports/user_admin_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The owner's export of ONE player's details (NK429, the owner's
/// decision of 2026-12-18): one player a request, the owner alone
/// (never another admin, the mobile route itself never the caller),
/// one scope of h2h / monthly / friends / all, read-only.
///
/// A narrow, itself-audited exception to the never-a-bulk-view rule:
/// the audit row is written BEFORE the data is read out, and a failed
/// audit write refuses the export (Security ADR 2.4, the ledger read's
/// own rule). Nothing is stored or scored; the export only reads.
final class ExportPlayerDetails {
  const ExportPlayerDetails({
    required UserAdminRepository users,
    required PlayerExportSource source,
    required OwnerNotices owners,
    required AuditRecorder auditRecorder,
    this.participantUser,
  }) : _users = users,
       _source = source,
       _owners = owners,
       _audit = auditRecorder;

  final UserAdminRepository _users;
  final PlayerExportSource _source;
  final OwnerNotices _owners;
  final AuditRecorder _audit;

  /// NK430: the account behind a season-participant id, the id the boards
  /// carry (null when no such participant). Read only for a call that says
  /// `byParticipant`, and only AFTER the owner gate.
  final Future<Result<UserId?>> Function(String participantId)? participantUser;

  static const Set<String> _scopes = {'h2h', 'monthly', 'friends', 'all'};
  static const Set<String> _formats = {'xlsx', 'pdf'};

  /// Reads one player's export for [userId]. [scope] and [format] are
  /// the caller's choice, validated before anything else; the file
  /// itself is built by the server, not here.
  Future<Result<(PlayerExportData, bool)>> call({
    required AuthenticatedUser principal,
    required String userId,
    required String scope,
    required String format,
    bool byParticipant = false,
    DateTime? month,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.admin);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    if (!_scopes.contains(scope)) {
      return const Result.err(
        AppError.validation(
          'admin.export_scope_unknown',
          'The export scope must be h2h, monthly, friends or all',
        ),
      );
    }
    if (!_formats.contains(format)) {
      return const Result.err(
        AppError.validation(
          'admin.export_format_unknown',
          'The export format must be xlsx or pdf',
        ),
      );
    }
    final id = UserId.tryParse(userId);
    if (id is Err<UserId>) {
      return Result.err(id.error);
    }
    var user = (id as Ok<UserId>).value;
    final isOwner = await _owners.isOwner(principal.userId);
    if (isOwner is Err<bool>) {
      return Result.err(isOwner.error);
    }
    if ((isOwner as Ok<bool>).value != true) {
      return const Result.err(
        AppError.invariant(
          'admin.owner_only',
          'Exporting a player details is for the owner alone',
        ),
      );
    }
    if (byParticipant) {
      // NK430: the owner gate above has run, so an unknown participant
      // answers the owner alone (no lookup oracle for any other caller).
      final resolve = participantUser;
      if (resolve == null) {
        return const Result.err(
          AppError.validation(
            'admin.export_participant_unsupported',
            'This export was not wired to read a participant id',
          ),
        );
      }
      final resolved = await resolve(userId);
      if (resolved is Err<UserId?>) {
        return Result.err(resolved.error);
      }
      final account = (resolved as Ok<UserId?>).value;
      if (account == null) {
        return const Result.err(
          AppError.invariant(
            'admin.participant_not_found',
            'No such player to export',
          ),
        );
      }
      user = account;
    }
    final found = await _users.findUserById(user);
    if (found is Err<User?>) {
      return Result.err(found.error);
    }
    if ((found as Ok<User?>).value == null) {
      return const Result.err(
        AppError.invariant(
          'admin.participant_not_found',
          'No such player to export',
        ),
      );
    }
    final read = await _source.read(
      user: user,
      h2h: scope == 'h2h' || scope == 'all',
      monthly: scope == 'monthly' || scope == 'all',
      friends: scope == 'friends' || scope == 'all',
      month: month,
    );
    if (read is Err<(PlayerExportData, bool)>) {
      return Result.err(read.error);
    }
    // The audit row BEFORE the bytes are served; a failed write refuses.
    final audited = await _audit.record(
      actorId: principal.userId,
      action: AuditAction.playerExportGenerated,
      targetRef: user.value,
      reason: month == null
          ? 'scope=$scope, format=$format'
          : 'scope=$scope, format=$format, '
                'month=${month.year}-${month.month.toString().padLeft(2, '0')}',
    );
    if (audited is Err<AuditEntry>) {
      return Result.err(audited.error);
    }
    return read;
  }
}
