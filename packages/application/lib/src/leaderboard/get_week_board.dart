import 'package:application/src/identity/authorization.dart';
import 'package:application/src/leaderboard/week_final_board.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Query use-case: read a week's board -- the current week, or the week that
/// starts on a given Monday.
///
/// Like the month's board this is live and partial by construction: it shows
/// whatever has been scored so far, and the week's points are still the ones
/// `ScoreFixture` stored (Axiom 5). Any signed-in player may read it: the
/// week belongs to no season, so there is no membership to gate on.
///
/// Refused: a week that has not opened yet (`week.not_started`, validation:
/// its board would be empty by definition and a future date is a client
/// error), a start that is not `YYYY-MM-DD` or not a real day
/// (`week.start_malformed`) and a start that is not a Monday
/// (`week.not_monday`).
///
/// Never throws; returns a typed [Result].
final class GetWeekBoard {
  /// Creates the use-case over the board builder.
  const GetWeekBoard({required WeekFinalBoard weekFinalBoard})
    : _board = weekFinalBoard;

  final WeekFinalBoard _board;

  /// Returns the board of the week starting on [start] (`YYYY-MM-DD`, a
  /// Monday), or of the week containing [now] when [start] is absent.
  Future<Result<WeekBoard>> call({
    required AuthenticatedUser principal,
    required DateTime now,
    String? start,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final WeekWindow window;
    if (start == null) {
      window = WeekWindow.containing(now);
    } else {
      final parsed = WeekWindow.tryParse(start);
      if (parsed is Err<WeekWindow>) {
        return Result.err(parsed.error);
      }
      window = (parsed as Ok<WeekWindow>).value;
    }

    if (!window.hasStartedAt(now)) {
      return const Result.err(
        AppError.validation(
          'week.not_started',
          'That week has not started yet',
        ),
      );
    }
    return _board.board(window);
  }
}
