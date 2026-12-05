/// Use-cases: the champions of the weeks, for everyone signed in
/// (migration 0231, script 418).
library;

import 'package:application/src/identity/authorization.dart';
import 'package:application/src/identity/ports/user_directory.dart';
import 'package:application/src/leaderboard/ports/week_champion_repository.dart';
import 'package:application/src/leaderboard/ports/week_podium_repository.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Lists the standing champions of the weeks, newest week first. The app
/// shows the newest week's celebration for [celebrationWindow] from the
/// week's end -- from the end, not from the crowning, like the month's -- then
/// keeps the champion in the records.
///
/// Never throws; returns a typed [Result].
final class ListWeekChampions {
  /// Creates the use-case over its store.
  const ListWeekChampions({required WeekChampionRepository champions})
    : _champions = champions;

  final WeekChampionRepository _champions;

  /// How long the celebration is shown, counted from the week's end
  /// (decided 2026-12-04: a day; the month's is two).
  static const Duration celebrationWindow = Duration(hours: 24);

  /// Until when [champion]'s celebration runs: [celebrationWindow] after
  /// the week closed.
  static DateTime celebrateUntil(WeekChampion champion) =>
      champion.week.endAt.toUtc().add(celebrationWindow);

  /// One champion a week at most, so a year of weeks.
  static const int limit = 52;

  /// Runs the use-case for [principal].
  Future<Result<List<WeekChampion>>> call({
    required AuthenticatedUser principal,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    return _champions.list(limit: limit);
  }
}

/// Lists the standing podium places (second and third) of the weeks, newest
/// week first, the decoration beside the champions.
///
/// Never throws; returns a typed [Result].
final class ListWeekPodium {
  /// Creates the use-case over its store.
  const ListWeekPodium({required WeekPodiumRepository podium})
    : _podium = podium;

  final WeekPodiumRepository _podium;

  /// Two places a week at most, over a year of weeks.
  static const int limit = ListWeekChampions.limit * 2;

  /// Runs the use-case for [principal].
  Future<Result<List<WeekPodiumPlace>>> call({
    required AuthenticatedUser principal,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    return _podium.list(limit: limit);
  }
}

/// Reads the celebration picture of [userId] in the week starting on
/// [week] (`YYYY-MM-DD`, a Monday); `Ok(null)` when there is none. The
/// picture is shown to every player, like the avatars on the boards.
///
/// Never throws; returns a typed [Result].
final class ReadWeekChampionPhoto {
  /// Creates the use-case over its store.
  const ReadWeekChampionPhoto({required WeekChampionRepository champions})
    : _champions = champions;

  final WeekChampionRepository _champions;

  /// Runs the use-case for [principal].
  Future<Result<StoredAvatar?>> call({
    required AuthenticatedUser principal,
    required String week,
    required String userId,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final weekResult = WeekWindow.tryParse(week);
    if (weekResult is Err<WeekWindow>) {
      return Result.err(weekResult.error);
    }
    final userResult = UserId.tryParse(userId);
    if (userResult is Err<UserId>) {
      return Result.err(userResult.error);
    }
    return _champions.photo(
      week: (weekResult as Ok<WeekWindow>).value,
      user: (userResult as Ok<UserId>).value,
    );
  }
}
