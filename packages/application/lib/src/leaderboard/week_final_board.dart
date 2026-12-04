import 'package:application/src/leaderboard/ports/week_readers.dart';
import 'package:application/src/ledger/ports/participant_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Builds a week's board the way the month's final board is built
/// (`MonthFinalBoard`): the stored totals of every fixture that kicked off in
/// the week, ranked by `WeekBoard.rank`.
///
/// Three reads make it: the week's fixtures and their totals per player, the
/// points each of those players held over the tie-break span
/// (`WeekWindow.tieBreakSpan`), and the names and pictures. The tie-break
/// span is read only when somebody was scored in the week. No movement
/// arrows: a week has no daily snapshot to compare with.
///
/// Never throws; returns a typed [Result].
final class WeekFinalBoard {
  /// Creates the board over its readers.
  const WeekFinalBoard({
    required WeekFixtureReader weekFixtureReader,
    required WeekTotalsReader weekTotalsReader,
    required ParticipantReader participantReader,
  }) : _fixtures = weekFixtureReader,
       _totals = weekTotalsReader,
       _participants = participantReader;

  final WeekFixtureReader _fixtures;
  final WeekTotalsReader _totals;
  final ParticipantReader _participants;

  /// The whole board of [window], as it stands now.
  Future<Result<WeekBoard>> board(WeekWindow window) async {
    final weekTotals = await _totalsBetween(window.startAt, window.endAt);
    if (weekTotals is Err<List<WeekPlayerTotals>>) {
      return Result.err(weekTotals.error);
    }
    final totals = (weekTotals as Ok<List<WeekPlayerTotals>>).value;
    if (totals.isEmpty) {
      return WeekBoard.rank(
        window: window,
        totals: const <WeekPlayerTotals>[],
        displayNames: const <String, String>{},
      );
    }

    final span = window.tieBreakSpan;
    final priorTotals = await _totalsBetween(span.fromAt, span.toAt);
    if (priorTotals is Err<List<WeekPlayerTotals>>) {
      return Result.err(priorTotals.error);
    }

    final ids = <ParticipantId>{
      for (final line in totals) line.participantId,
    }.toList(growable: false);
    final namesResult = await _participants.findDisplayNames(ids);
    if (namesResult is Err<Map<String, String>>) {
      return Result.err(namesResult.error);
    }
    // A picture is decoration: a failed read leaves the pictures out rather
    // than failing the board, as on the monthly board.
    final avatars = switch (await _participants.findAvatarRefs(ids)) {
      Ok<Map<String, ParticipantAvatarRef>>(:final value) => value,
      Err<Map<String, ParticipantAvatarRef>>() =>
        const <String, ParticipantAvatarRef>{},
    };

    return WeekBoard.rank(
      window: window,
      totals: totals,
      displayNames: (namesResult as Ok<Map<String, String>>).value,
      priorPoints: {
        for (final line in (priorTotals as Ok<List<WeekPlayerTotals>>).value)
          line.userId.value: line.totalPoints,
      },
      avatarUserIds: {
        for (final entry in avatars.entries) entry.key: entry.value.userId,
      },
      avatarUpdatedAt: {
        for (final entry in avatars.entries) entry.key: entry.value.updatedAt,
      },
    );
  }

  /// The first [limit] lines of [window]'s board, never cutting a tie for
  /// first place: every player level for the crown with the first
  /// (`WeekBoard.levelForCrown`) is always included.
  Future<Result<List<WeekBoardEntry>>> top(
    WeekWindow window, {
    required int limit,
  }) async {
    final boardResult = await board(window);
    if (boardResult is Err<WeekBoard>) {
      return Result.err(boardResult.error);
    }
    final week = (boardResult as Ok<WeekBoard>).value;
    final int leaders = week.leaders.length;
    final int take = leaders > limit ? leaders : limit;
    return Result.ok(
      List<WeekBoardEntry>.unmodifiable(week.entries.take(take)),
    );
  }

  Future<Result<List<WeekPlayerTotals>>> _totalsBetween(
    DateTime fromAt,
    DateTime toAt,
  ) async {
    final fixturesResult = await _fixtures.fixturesBetween(
      fromAt: fromAt,
      toAt: toAt,
    );
    if (fixturesResult is Err<List<FixtureRef>>) {
      return Result.err(fixturesResult.error);
    }
    final fixtures = (fixturesResult as Ok<List<FixtureRef>>).value;
    if (fixtures.isEmpty) {
      return const Result.ok(<WeekPlayerTotals>[]);
    }
    return _totals.totalsByUser(fixtures);
  }
}
