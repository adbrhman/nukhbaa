// NK420a_01
/// The champions of the weekly contest (script 420a), for the celebration at
/// the top of the week tab and, later, the weeks' record.
///
/// The server owns who is crowned and when the celebration ends
/// (`celebrate_until`, a day after the week's end, script 418a). This only
/// reads that list and tells which crowning is still being celebrated at a
/// given instant: it ranks and decides nothing.
library;

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared/shared.dart';

import '../../core/providers.dart';

/// `GET /weeks` -- every crowned week, newest first, with the podium beside
/// it (`WeekChampionsDto.podiumOf`).
///
/// Not auto-disposed, like `monthChampionsProvider`: the leaderboard tab
/// stays alive, and a pull to refresh invalidates it, so a crowning made
/// while the app is open shows up with the next pull.
final weekChampionsProvider = FutureProvider<WeekChampionsDto>((ref) async {
  final LeaderboardsApi api = ref.watch(leaderboardsApiProvider);
  return switch (await api.weekChampions()) {
    Ok<WeekChampionsDto>(:final value) => value,
    Err<WeekChampionsDto>(:final error) => throw error,
  };
});

/// The champion whose celebration is running at [nowUtc]: the newest week
/// whose `celebrate_until` (set by the server) has not been reached. Null
/// when there is none, when [list] has not loaded, or when a row's end is
/// unreadable -- a celebration left out is never an error on a board.
///
/// The newest week is chosen by its Monday key (`YYYY-MM-DD`, which sorts as
/// dates do), not by the order of the list. The comparison is against the
/// instant passed in, never the device clock, so a test can place it on
/// either side of the boundary.
WeekChampionDto? celebratingWeekChampion(
  WeekChampionsDto? list,
  DateTime nowUtc,
) {
  if (list == null) return null;
  WeekChampionDto? running;
  for (final WeekChampionDto champion in list.champions) {
    final DateTime? until = DateTime.tryParse(champion.celebrateUntil);
    if (until == null || !nowUtc.isBefore(until)) continue;
    if (running == null || champion.week.compareTo(running.week) > 0) {
      running = champion;
    }
  }
  return running;
}
