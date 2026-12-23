/// Every group of a head-to-head month read together, for the months with
/// seat swaps (NK183, migration 0189).
library;

import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Whether [sheet] holds a seat that changed hands this month: a member who
/// came in after round 1 or left before the end.
bool h2hSheetHasSwaps(H2hGroupSheet sheet) => sheet.members.any(
  (member) => member.fromRound > 1 || member.untilRound != null,
);

/// The members of [sheet] who hold their seat in round [round].
List<H2hMember> h2hMembersIn(H2hGroupSheet sheet, int round) => [
  for (final member in sheet.members)
    if (member.activeIn(round)) member,
];

/// The members of [sheet] who hold their seat now (no swap took it).
List<H2hMember> h2hCurrentMembers(H2hGroupSheet sheet) => [
  for (final member in sheet.members)
    if (member.current) member,
];

/// Every group of a month with its sheet.
///
/// A seat swap moves a player to another group. Until round 7 of November
/// 2026 he keeps his own month (the owner's decision of 2026-10-31): his
/// league points, prediction points and exact scorelines are the sum of what
/// he did in every group he played in. From a swap at round 7 or later the
/// record stays with the seat instead (NK216, decided 2026-11-07): the one
/// who takes a seat takes what it had, as a reserve takes a place. A round is
/// played in the group where the player held a seat in it
/// ([H2hLeaguePolicy.table] with the members' rounds), so each match is
/// counted once; this book adds the parts up per player
/// ([H2hLeaguePolicy.mergeStandings]) and ranks a group by the players who
/// hold its seats now.
///
/// Without a swap a player's month is his one group's table, and the
/// readers keep reading one sheet; this book is loaded only when the
/// group read has a swap ([h2hSheetHasSwaps]).
final class H2hMonthBook {
  H2hMonthBook._(this.groups, this.sheets, this.monthStart);

  /// NK450: the month, for the January 2027 stand-ins; null when unknown.
  final DateTime? monthStart;

  /// The groups of the month.
  final List<H2hGroupRef> groups;

  /// Each group's sheet, keyed by group.
  final Map<H2hLeagueId, H2hGroupSheet> sheets;

  /// A book of sheets already read, one per group of [groups].
  factory H2hMonthBook.of({
    required List<H2hGroupRef> groups,
    required Map<H2hLeagueId, H2hGroupSheet> sheets,
    DateTime? monthStart,
  }) => H2hMonthBook._(
    List<H2hGroupRef>.unmodifiable(groups),
    Map<H2hLeagueId, H2hGroupSheet>.unmodifiable(sheets),
    monthStart,
  );

  /// How many groups' sheets one [load] reads at the same time (tmo03a,
  /// 2026-12-10). Each group's sheet is four statements, and read one after
  /// another a player's request spent about four seconds in the database
  /// (68 to 71 statements in the logs); four at a time cuts that to a
  /// fraction and holds at most four of the pool's connections for one
  /// request.
  static const int concurrentReads = 4;

  /// Reads every group of [monthStart] over [rounds]. [known] is a sheet
  /// already read, reused for its group. The sheets are read
  /// [concurrentReads] at a time and put in the book in the groups' order; a
  /// group whose read fails fails the book, and no further group is started.
  static Future<Result<H2hMonthBook>> load({
    required H2hLeagueStore leagues,
    required H2hSheetReader reader,
    required DateTime monthStart,
    required List<H2hRound> rounds,
    Map<H2hLeagueId, H2hGroupSheet> known = const {},
  }) async {
    final groupsResult = await leagues.groupsOf(monthStart);
    if (groupsResult is Err<List<H2hGroupRef>>) {
      return Result.err(groupsResult.error);
    }
    final groups = (groupsResult as Ok<List<H2hGroupRef>>).value;
    final missing = <H2hGroupRef>[
      for (final group in groups)
        if (known[group.leagueId] == null) group,
    ];
    final read = List<Result<H2hGroupSheet>?>.filled(missing.length, null);
    var next = 0;
    var failed = false;
    Future<void> worker() async {
      while (!failed && next < missing.length) {
        final index = next++;
        final result = await reader.sheetOf(
          leagueId: missing[index].leagueId,
          rounds: rounds,
        );
        read[index] = result;
        if (result is Err<H2hGroupSheet>) {
          failed = true;
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < concurrentReads && i < missing.length; i++) worker(),
    ]);

    final sheets = <H2hLeagueId, H2hGroupSheet>{};
    var cursor = 0;
    for (final group in groups) {
      final have = known[group.leagueId];
      if (have != null) {
        sheets[group.leagueId] = have;
        continue;
      }
      final sheetResult = read[cursor++];
      if (sheetResult == null) {
        continue;
      }
      if (sheetResult is Err<H2hGroupSheet>) {
        return Result.err(sheetResult.error);
      }
      sheets[group.leagueId] = (sheetResult as Ok<H2hGroupSheet>).value;
    }
    return Result.ok(H2hMonthBook._(groups, sheets, monthStart));
  }

  /// Every player's month over [rounds], put together from every group he
  /// held a seat in, read at the seat he holds now (else his last one).
  ///
  /// NK216 (owner's decision of 2026-11-07): from round 7 of November 2026 a
  /// seat's record stays with the seat. Whoever takes a seat counts what it
  /// had, and whoever leaves it takes the record of the seat he moves to
  /// ([H2hLeaguePolicy.seatRecords]); his own matches stay his own.
  Map<UserId, H2hStanding> standings(List<H2hRoundRef> rounds) {
    final parts = <UserId, List<H2hStanding>>{};
    final given = <UserId, List<H2hStanding>>{};
    final taken = <UserId, List<H2hStanding>>{};
    final seatOf = <UserId, H2hMember>{};
    for (final group in groups) {
      final sheet = sheets[group.leagueId];
      if (sheet == null) {
        continue;
      }
      final month = monthStart ?? (rounds.isEmpty ? null : rounds.first.day);
      final table = H2hLeaguePolicy.table(
        standIns:
            month != null &&
            H2hLeaguePolicy.usesStandIns(
              monthStart: month,
              division: group.division,
              groupIndex: group.groupIndex,
            ),
        capacity: group.capacity,
        members: sheet.members,
        rounds: rounds,
        scores: sheet.scores,
        turns: sheet.turns,
      );
      if (rounds.isEmpty) {
        for (final standing in table) {
          (parts[standing.userId] ??= <H2hStanding>[]).add(standing);
        }
      } else {
        // NK216_7
        final records = H2hLeaguePolicy.seatRecords(
          members: sheet.members,
          table: table,
          day: rounds.first.day,
        );
        for (final entry in records.kept.entries) {
          (parts[entry.key] ??= <H2hStanding>[]).addAll(entry.value);
        }
        for (final entry in records.given.entries) {
          (given[entry.key] ??= <H2hStanding>[]).addAll(entry.value);
        }
        for (final entry in records.taken.entries) {
          (taken[entry.key] ??= <H2hStanding>[]).addAll(entry.value);
        }
      }
      for (final member in sheet.members) {
        final seen = seatOf[member.userId];
        if (seen == null ||
            (member.current && !seen.current) ||
            (member.current == seen.current &&
                member.fromRound > seen.fromRound)) {
          seatOf[member.userId] = member;
        }
      }
    }
    final players = <UserId>{...parts.keys, ...given.keys, ...taken.keys};
    return {
      for (final player in players)
        if (seatOf[player] != null)
          player: H2hLeaguePolicy.mergeStandings(
            parts: parts[player] ?? const <H2hStanding>[],
            seat: seatOf[player]!,
            given: given[player] ?? const <H2hStanding>[],
            taken: taken[player] ?? const <H2hStanding>[],
          ),
    };
  }

  /// The table of [leagueId] over [rounds]: the players who hold its seats
  /// now, each with his whole month, best first.
  List<H2hPlacing> placingsOf(
    H2hLeagueId leagueId,
    List<H2hRoundRef> rounds, {
    Map<UserId, H2hStanding>? merged,
  }) {
    final sheet = sheets[leagueId];
    if (sheet == null) {
      return const <H2hPlacing>[];
    }
    final all = merged ?? standings(rounds);
    return H2hLeaguePolicy.order([
      for (final member in h2hCurrentMembers(sheet))
        if (all[member.userId] != null) all[member.userId]!,
    ]);
  }
}
