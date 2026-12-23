import 'package:application/src/admin/ports/player_export_source.dart';
import 'package:application/src/admin/ports/player_points_reader.dart';
import 'package:application/src/gamification/h2h_month_book.dart';
import 'package:application/src/gamification/ports/friend_duel_sheet_reader.dart';
import 'package:application/src/gamification/ports/h2h_league_store.dart';
import 'package:application/src/gamification/ports/h2h_round_store.dart';
import 'package:application/src/gamification/ports/h2h_seat_move_store.dart';
import 'package:application/src/gamification/ports/h2h_sheet_reader.dart';
import 'package:application/src/gamification/ports/weekly_league_profile_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// [PlayerExportSource] over the ports the boards already read (NK429):
/// the head-to-head months through [H2hMonthBook] (the table, the
/// rounds, the seat moves), the monthly ledger through
/// [PlayerPointsReader], the rooms through [FriendDuelSheetReader]. The
/// player's own read is asked once per month and the opponents' names
/// once per month through [WeeklyLeagueProfileReader].
///
/// Never throws (Application ADR 2); every failure is a typed
/// [Result.err].
final class ReadPlayerExport implements PlayerExportSource {
  const ReadPlayerExport({
    required this.player,
    required this.months,
    required this.roomsOf,
    required this.seasons,
    required this.leagues,
    required this.rounds,
    required this.sheets,
    required this.moves,
    required this.profiles,
    required this.points,
    required this.duelSheets,
  });

  /// The player's display name, or null when no such account exists.
  final Future<Result<String?>> Function(UserId user) player;

  /// The head-to-head months he sat in (first days, oldest first).
  final Future<Result<List<DateTime>>> Function(UserId user) months;

  /// His challenge rooms: (duel id, room name, group name, creation
  /// instant), oldest first.
  final Future<Result<List<PlayerExportRoomRef>>> Function(UserId user) roomsOf;

  /// The monthly seasons, newest first.
  final Future<Result<List<CompetitionSeason>>> Function() seasons;

  final H2hLeagueStore leagues;
  final H2hRoundStore rounds;
  final H2hSheetReader sheets;
  final H2hSeatMoveStore moves;
  final WeeklyLeagueProfileReader profiles;
  final PlayerPointsReader points;
  final FriendDuelSheetReader duelSheets;

  @override
  Future<Result<(PlayerExportData, bool)>> read({
    required UserId user,
    required bool h2h,
    required bool monthly,
    required bool friends,
    DateTime? month,
  }) async {
    var left = playerExportRowCap;
    var truncated = false;
    // 435: the month pick (null = every month); the loops below name their
    // own `month`, so the pick is kept under another name.
    final only = month;

    final name = await player(user);
    if (name is Err<String?>) {
      return Result.err(name.error);
    }
    final displayName = (name as Ok<String?>).value;
    if (displayName == null) {
      return const Result.err(
        AppError.invariant(
          'admin.participant_not_found',
          'No such player to export',
        ),
      );
    }

    final h2hMonths = <H2hExportMonth>[];
    if (h2h) {
      final monthList = await months(user);
      if (monthList is Err<List<DateTime>>) {
        return Result.err(monthList.error);
      }
      for (final month in (monthList as Ok<List<DateTime>>).value) {
        if (only != null && !_sameMonth(month, only)) {
          continue;
        }
        final built = await _h2hMonth(user, month, () {
          if (left <= 0) {
            truncated = true;
            return false;
          }
          left--;
          return true;
        });
        if (built is Err<H2hExportMonth>) {
          return Result.err(built.error);
        }
        final monthData = (built as Ok<H2hExportMonth>).value;
        h2hMonths.add(monthData);
      }
    }

    final monthlyMonths = <MonthlyExportMonth>[];
    if (monthly) {
      final seasonList = await seasons();
      if (seasonList is Err<List<CompetitionSeason>>) {
        return Result.err(seasonList.error);
      }
      for (final season in (seasonList as Ok<List<CompetitionSeason>>).value) {
        if (only != null && !_seasonHolds(season, only)) {
          continue;
        }
        final month = await points.pointsOf(user: user, season: season.id);
        if (month is Err<PlayerMonthPoints>) {
          return Result.err(month.error);
        }
        final data = (month as Ok<PlayerMonthPoints>).value;
        if (data.participantId == null) {
          continue;
        }
        if (left <= 0) {
          truncated = true;
          break;
        }
        if (data.entries.length > left) {
          truncated = true;
          monthlyMonths.add(
            MonthlyExportMonth(
              label: season.label,
              monthPoints: data.monthPoints,
              entries: data.entries.sublist(0, left),
            ),
          );
          left = 0;
          break;
        }
        left -= data.entries.length;
        monthlyMonths.add(
          MonthlyExportMonth(
            label: season.label,
            monthPoints: data.monthPoints,
            entries: data.entries,
          ),
        );
      }
    }

    final rooms = <FriendsExportRoom>[];
    if (friends) {
      final roomList = await roomsOf(user);
      if (roomList is Err<List<PlayerExportRoomRef>>) {
        return Result.err(roomList.error);
      }
      for (final room in (roomList as Ok<List<PlayerExportRoomRef>>).value) {
        if (only != null && !_sameMonth(room.createdAt, only)) {
          continue;
        }
        final duelId = FriendDuelId.tryParse(room.duelId);
        if (duelId is Err<FriendDuelId>) {
          continue;
        }
        final epoch = DateTime.utc(2026, 1, 1);
        final duel = FriendDuel.fromStored(
          id: (duelId as Ok<FriendDuelId>).value,
          groupId: const GroupId('00000000-0000-4000-8000-000000000000'),
          creatorId: user,
          name: room.room,
          size: 2,
          status: FriendDuelStatus.finished,
          approvedBy: user,
          approvedAt: epoch,
          suspendedAt: null,
          deletedAt: null,
          createdAt: epoch,
        );
        final sheet = await duelSheets.sheetOf(duel);
        if (sheet is Err<FriendDuelSheet>) {
          return Result.err(sheet.error);
        }
        final data = (sheet as Ok<FriendDuelSheet>).value;
        final roundRows = <H2hExportRound>[];
        for (final score in data.scores) {
          if (score.userId != user) {
            continue;
          }
          if (left <= 0) {
            truncated = true;
            break;
          }
          left--;
          roundRows.add(
            H2hExportRound(
              round: score.round,
              day: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
              opponent: '',
              points: score.points,
              exactCount: score.exactCount,
              present: true,
            ),
          );
        }
        rooms.add(
          FriendsExportRoom(
            room: room.room,
            groupName: room.group,
            rounds: roundRows,
          ),
        );
      }
    }

    return Result.ok((
      PlayerExportData(
        shortId: user.value.length >= 8
            ? user.value.substring(0, 8)
            : user.value,
        displayName: displayName,
        h2hMonths: List<H2hExportMonth>.unmodifiable(h2hMonths),
        monthlyMonths: List<MonthlyExportMonth>.unmodifiable(monthlyMonths),
        rooms: List<FriendsExportRoom>.unmodifiable(rooms),
      ),
      truncated,
    ));
  }

  /// Whether [a] falls in the calendar month of [b], read on the Riyadh
  /// clock (UTC+3): a month opens at 00:00 Riyadh, so a room made at 00:30
  /// on 1 January belongs to January, not to the December of its UTC day.
  /// [b] is a month's first day.
  static bool _sameMonth(DateTime a, DateTime b) {
    final riyadh = a.toUtc().add(const Duration(hours: 3));
    return riyadh.year == b.year && riyadh.month == b.month;
  }

  /// Whether [season] is the monthly season of [month]: the middle of that
  /// month lies inside the season, so a season that starts at a local
  /// midnight is still found.
  static bool _seasonHolds(CompetitionSeason season, DateTime month) {
    final middle = DateTime.utc(month.year, month.month, 15, 12);
    return !middle.isBefore(season.startAt) && middle.isBefore(season.endAt);
  }

  /// One head-to-head month of [user]: the month book over his groups
  /// only, his place, his rounds with named opponents, his moves.
  Future<Result<H2hExportMonth>> _h2hMonth(
    UserId user,
    DateTime month,
    bool Function() take,
  ) async {
    final drawn = await leagues.groupsOf(month);
    if (drawn is Err<List<H2hGroupRef>>) {
      return Result.err(drawn.error);
    }
    final roundRefs = await rounds.roundsOf(month);
    if (roundRefs is Err<List<H2hRound>>) {
      return Result.err(roundRefs.error);
    }
    final roundList = (roundRefs as Ok<List<H2hRound>>).value;
    final refs = roundList.map((r) => r.ref).toList();
    final monthSheets = <H2hLeagueId, H2hGroupSheet>{};
    var groupNumber = 0;
    H2hGroupRef? hisGroup;
    for (final group in (drawn as Ok<List<H2hGroupRef>>).value) {
      final sheet = await sheets.sheetOf(
        leagueId: group.leagueId,
        rounds: roundList,
      );
      if (sheet is Err<H2hGroupSheet>) {
        return Result.err(sheet.error);
      }
      final data = (sheet as Ok<H2hGroupSheet>).value;
      monthSheets[group.leagueId] = data;
      if (hisGroup == null && data.members.any((m) => m.userId == user)) {
        hisGroup = group;
      }
    }
    if (hisGroup == null) {
      // The seat table moved him out of every drawn sheet this month
      // (a stored member row without a drawn group); nothing to say.
      return Result.err(
        AppError.invariant(
          'admin.participant_not_found',
          'The player sat in no group of the month',
        ),
      );
    }
    final book = H2hMonthBook.of(
      groups: [hisGroup],
      sheets: {hisGroup.leagueId: monthSheets[hisGroup.leagueId]!},
      monthStart: month,
    );
    final table = book.standings(refs);
    final placings = book.placingsOf(hisGroup.leagueId, refs, merged: table);
    final standing = table[user];
    if (standing == null) {
      return Result.err(
        AppError.invariant(
          'admin.participant_not_found',
          'The player sat in no group of the month',
        ),
      );
    }
    var rank = 0;
    for (final placing in placings) {
      if (placing.standing.userId == user) {
        rank = placing.rank;
      }
    }
    final opponents = <UserId>{};
    for (final match in standing.matches) {
      final id = match.opponentId;
      if (id != null) {
        opponents.add(id);
      }
    }
    for (final member in monthSheets[hisGroup.leagueId]!.members) {
      opponents.add(member.userId);
    }
    final names = await profiles.profilesOf(opponents.toList());
    if (names is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return Result.err(names.error);
    }
    final nameMap = (names as Ok<Map<UserId, WeeklyLeagueMemberProfile>>).value;
    String nameOf(UserId id) => nameMap[id]?.displayName ?? 'لاعب محذوف';
    final roundRows = <H2hExportRound>[];
    for (final match in standing.matches) {
      if (!take()) {
        break;
      }
      roundRows.add(
        H2hExportRound(
          round: match.round,
          day: match.day,
          opponent: match.opponentId == null
              ? 'مقعد شاغر'
              : nameOf(match.opponentId!),
          points: match.points,
          exactCount: 0,
          present: match.present,
        ),
      );
    }
    final moveRows = <H2hExportMove>[];
    final storedMoves = await moves.movesOf(month);
    if (storedMoves is Err<List<H2hSeatMove>>) {
      return Result.err(storedMoves.error);
    }
    for (final move in (storedMoves as Ok<List<H2hSeatMove>>).value) {
      if (move.inUser != user && move.outUser != user) {
        continue;
      }
      if (!take()) {
        break;
      }
      moveRows.add(
        H2hExportMove(
          fromRound: move.fromRound,
          kind: move.kind.wireName,
          reason: move.reason ?? '',
        ),
      );
    }
    return Result.ok(
      H2hExportMonth(
        monthStart: month,
        group: 'المجموعة ${groupNumber + 1}',
        rank: rank,
        won: standing.won,
        drawn: standing.drawn,
        lost: standing.lost,
        pointsFor: standing.pointsFor,
        exactCount: standing.exactCount,
        rounds: roundRows,
        moves: moveRows,
      ),
    );
  }
}
