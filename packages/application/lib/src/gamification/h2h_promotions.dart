/// The cup seats the groups past 16 earned in a month (season plan).
library;

import 'package:application/src/gamification/h2h_month_book.dart';
import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The players who take a seat of المجموعة 1 to 16 next month, by their
/// place in a group past 16 in [month] (`H2hSeasonPlan.promotedOf`).
Future<Result<Set<UserId>>> h2hPromotedFrom({
  required H2hLeagueStore leagues,
  required H2hRoundStore rounds,
  required H2hSheetReader sheets,
  required DateTime month,
}) async {
  final roundsResult = await rounds.roundsOf(month);
  if (roundsResult is Err<List<H2hRound>>) {
    return Result.err(roundsResult.error);
  }
  final monthRounds = (roundsResult as Ok<List<H2hRound>>).value;
  final bookResult = await H2hMonthBook.load(
    leagues: leagues,
    reader: sheets,
    monthStart: month,
    rounds: monthRounds,
  );
  if (bookResult is Err<H2hMonthBook>) {
    return Result.err(bookResult.error);
  }
  final book = (bookResult as Ok<H2hMonthBook>).value;
  final voided = <int>{
    for (final sheet in book.sheets.values) ...sheet.voidRounds,
  };
  final played = <H2hRoundRef>[
    for (final round in monthRounds)
      if (round.locked && !voided.contains(round.number)) round.ref,
  ];
  if (played.isEmpty) {
    return const Result.ok(<UserId>{});
  }
  final merged = book.standings(played);
  final eliteCount = H2hLeaguePolicy.eliteGroupsOf(month);
  final promoted = <UserId>{};
  for (final group in book.groups) {
    final number = H2hLeaguePolicy.groupNumberOf(
      division: group.division,
      groupIndex: group.groupIndex,
      eliteGroupCount: eliteCount,
    );
    final sheet = book.sheets[group.leagueId];
    if (sheet == null || number <= H2hSeasonPlan.cupGroups) {
      continue;
    }
    promoted.addAll(
      H2hSeasonPlan.promotedOf(
        book.placingsOf(group.leagueId, played, merged: merged),
        members: h2hCurrentMembers(sheet).where((m) => !m.waiting).length,
      ),
    );
  }
  return Result.ok(promoted);
}
