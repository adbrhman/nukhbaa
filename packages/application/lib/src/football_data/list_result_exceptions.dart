/// Use-case: the matches the results sync left for an admin (plan R04a).
library;

import 'package:application/src/football_data/result_exception_board.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Reads [ResultExceptionBoard] for an admin.
///
/// Admin-only. Never throws; returns a typed [Result].
final class ListResultExceptions {
  /// Creates the use-case over the board the results sync fills.
  const ListResultExceptions({required ResultExceptionBoard board})
    : _board = board;

  final ResultExceptionBoard _board;

  /// Every entry, earliest kickoff first, on behalf of [principal].
  Result<List<ResultException>> call({required AuthenticatedUser principal}) {
    final auth = Authorization.requireRole(principal, PlatformRole.admin);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    return Result.ok(_board.all());
  }
}
