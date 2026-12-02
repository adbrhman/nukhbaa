import 'dart:typed_data';

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One uploaded team crest (script 397a, migration 0230).
final class TeamCrestLink {
  /// Creates the line.
  const TeamCrestLink({
    required this.team,
    required this.objectPath,
    required this.byteSize,
    required this.uploadedAt,
  });

  /// The team it belongs to.
  final TeamRef team;

  /// Its file in the bucket `crests` (`teams/<id>.1a2b3c4d.png`).
  final String objectPath;

  /// The file's size in bytes.
  final int byteSize;

  /// When it was last uploaded.
  final DateTime uploadedAt;
}

/// Port for `media.team_crest_links` (migration 0230): one crest per team.
/// A second upload for the same team replaces the first. The link, the
/// crest's description and the `uploaded` event are written in one
/// statement.
///
/// MUST NOT throw; an infrastructure failure is transient.
abstract interface class TeamCrestLinks {
  /// Every uploaded team crest.
  Future<Result<List<TeamCrestLink>>> links();

  /// Links [team] to [objectPath], replacing any earlier link, and keeps the
  /// event `uploaded` with [reason]. `Ok(false)` when there is no such team.
  Future<Result<bool>> upload({
    required TeamRef team,
    required String objectPath,
    required int byteSize,
    required String reason,
    required UserId by,
  });
}

/// Port: writes one crest file to the bucket `crests` (PNG only).
///
/// MUST NOT throw; an infrastructure failure is transient.
abstract interface class CrestFileUploader {
  /// Stores [bytes] at [objectPath], replacing a file already there.
  Future<Result<void>> put(String objectPath, Uint8List bytes);
}
