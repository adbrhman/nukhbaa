import 'dart:typed_data';

import 'package:application/src/identity/authorization.dart';
import 'package:application/src/media/ports/team_crest_links.dart';
import 'package:application/src/media/team_crest_path.dart';
import 'package:application/src/notification/owner_inbox.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Command use-case: uploads a team's crest (script 397b, decided by the
/// owner on 2026-12-02). The crest is tied to the team id on the server
/// (migration 0230); a second upload for the same team replaces the first.
///
/// Only an owner seat ([OwnerNotices.isOwner]); any other admin is refused
/// (`admin.owner_only`), a player by the role gate. The bytes are checked
/// here and never trusted from the client: the PNG signature and
/// [maxBytes]. The file is stored before it is linked, so a link never
/// points at a missing file. Never throws.
final class UploadTeamCrest {
  /// Creates the use-case over its collaborators.
  const UploadTeamCrest({
    required OwnerNotices owner,
    required CrestFileUploader files,
    required TeamCrestLinks links,
  }) : _owner = owner,
       _files = files,
       _links = links;

  final OwnerNotices _owner;
  final CrestFileUploader _files;
  final TeamCrestLinks _links;

  /// The largest file kept (the bucket `crests` limit, migration 0210).
  static const int maxBytes = 262144;

  /// The reason kept with the `uploaded` event: the upload route carries
  /// raw bytes and no reason field, and migration 0210 wants one.
  static const String eventReason = 'رفع المالك شعار الفريق';

  static const List<int> _pngSignature = <int>[
    0x89,
    0x50,
    0x4e,
    0x47,
    0x0d,
    0x0a,
    0x1a,
    0x0a,
  ];

  /// Stores [bytes] as the crest of [teamId] and links it; returns the
  /// file's path (`teams/<id>.<8 hex>.png`).
  Future<Result<String>> call({
    required AuthenticatedUser principal,
    required String? teamId,
    required Uint8List bytes,
  }) async {
    final Result<UserId> gate = await _ownerOnly(principal);
    if (gate is Err<UserId>) return Result.err(gate.error);
    final Result<TeamRef> team = TeamRef.tryParse(teamId);
    if (team is Err<TeamRef>) return Result.err(team.error);
    if (!_isPng(bytes)) return const Result.err(_notPng);
    if (bytes.length > maxBytes) return const Result.err(_tooLarge);
    final TeamRef ref = (team as Ok<TeamRef>).value;
    final String path = TeamCrestPath.of(ref, bytes);
    final Result<void> stored = await _files.put(path, bytes);
    if (stored is Err<void>) return Result.err(stored.error);
    final Result<bool> linked = await _links.upload(
      team: ref,
      objectPath: path,
      byteSize: bytes.length,
      reason: eventReason,
      by: (gate as Ok<UserId>).value,
    );
    if (linked is Err<bool>) return Result.err(linked.error);
    return (linked as Ok<bool>).value
        ? Result.ok(path)
        : const Result.err(_teamNotFound);
  }

  static bool _isPng(Uint8List bytes) {
    if (bytes.length < _pngSignature.length) return false;
    for (int i = 0; i < _pngSignature.length; i++) {
      if (bytes[i] != _pngSignature[i]) return false;
    }
    return true;
  }

  static const AppError _notPng = AppError.validation(
    'crest.not_png',
    'الملف ليس صورة PNG.',
  );

  static const AppError _tooLarge = AppError.validation(
    'crest.too_large',
    'حجم الشعار فوق 256 ك.ب.',
  );

  static const AppError _teamNotFound = AppError.invariant(
    'crest.team_not_found',
    'لا فريق بهذا المعرّف.',
  );

  /// The id of [principal] when he holds an owner seat; refused otherwise,
  /// and refused when the seat cannot be read.
  Future<Result<UserId>> _ownerOnly(AuthenticatedUser principal) async {
    final Result<AuthenticatedUser> role = Authorization.requireRole(
      principal,
      PlatformRole.admin,
    );
    if (role is Err<AuthenticatedUser>) return Result.err(role.error);
    final bool seated = switch (await _owner.isOwner(principal.userId)) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (!seated) {
      return const Result.err(
        AppError.invariant(
          'admin.owner_only',
          'رفع الشعارات للمشرف المالك وحده.',
        ),
      );
    }
    return Result.ok(principal.userId);
  }
}
