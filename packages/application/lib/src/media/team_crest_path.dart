import 'dart:typed_data';

import 'package:domain/domain.dart';

/// Where a team's crest file lives (script 397a, migration 0230):
/// `teams/<team id>.<8 hex>.png`, the shape `team_crest_links_path_check`
/// demands. The 8 hex digits are FNV-1a (32 bits) over the file's bytes: the
/// same file gives the same path, a new file gives a new one, so no phone
/// keeps an old copy. Not a security hash.
abstract final class TeamCrestPath {
  /// The path of [bytes] for [team], the id in lower case.
  static String of(TeamRef team, Uint8List bytes) =>
      'teams/${team.value.toLowerCase()}.${suffixOf(bytes)}.png';

  /// FNV-1a over [bytes], as 8 lower-case hex digits.
  static String suffixOf(Uint8List bytes) {
    int hash = 0x811c9dc5;
    for (final int byte in bytes) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
