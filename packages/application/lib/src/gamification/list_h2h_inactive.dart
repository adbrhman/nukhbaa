/// Use-case: the admin's list of the group of the absent and the
/// registered who never predicted (NK388, decided by the owner on
/// 2026-11-30).
library;

import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/h2h_inactive_reader.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Lists the group of the absent and the registered who never predicted:
/// one open group that plays no round, kept apart from the groups that
/// play so a new player who predicts never joins it. Its size is the
/// point: how many left, and how many never started.
///
/// Admin only. Never throws; returns a typed [Result].
final class ListH2hInactive {
  /// Creates the use-case over its collaborators.
  const ListH2hInactive({
    required H2hInactiveReader reader,
    required Clock clock,
  }) : _reader = reader,
       _clock = clock;

  final H2hInactiveReader _reader;
  final Clock _clock;

  /// The list as of now, for [principal].
  Future<Result<List<H2hInactivePlayer>>> call({
    required AuthenticatedUser principal,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.admin);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    return _reader.inactiveAt(_clock.nowUtc().toUtc());
  }
}
