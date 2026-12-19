import 'package:application/src/admin/ports/player_points_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The row cap of one export scope (the owner's decision 9): an
/// export is a support read, not a data dump; the cap keeps one
/// request bounded and the file honest about what it cut.
const int playerExportRowCap = 5000;

/// One challenge room of a player, as the reader lists it (NK429, 435):
/// the duel id, the room name, the group name and the instant the room was
/// created (a month pick keeps the rooms made in that month).
typedef PlayerExportRoomRef = ({
  String duelId,
  String room,
  String group,
  DateTime createdAt,
});

/// One round of one month of the head-to-head league, for the export
/// (NK429). The opponent is the name read once per month, not his id.
final class H2hExportRound {
  const H2hExportRound({
    required this.round,
    required this.day,
    required this.opponent,
    required this.points,
    required this.exactCount,
    required this.present,
  });

  final int round;
  final DateTime day;
  final String opponent;
  final int points;
  final int exactCount;
  final bool present;
}

/// One seat move of the month, for the export.
final class H2hExportMove {
  const H2hExportMove({
    required this.fromRound,
    required this.kind,
    required this.reason,
  });

  final int fromRound;
  final String kind;
  final String reason;
}

/// One month of the head-to-head league, for the export: the group, the
/// place, the table line, the rounds and the seat moves.
final class H2hExportMonth {
  const H2hExportMonth({
    required this.monthStart,
    required this.group,
    required this.rank,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.pointsFor,
    required this.exactCount,
    required this.rounds,
    required this.moves,
  });

  final DateTime monthStart;
  final String group;
  final int rank;
  final int won;
  final int drawn;
  final int lost;
  final int pointsFor;
  final int exactCount;
  final List<H2hExportRound> rounds;
  final List<H2hExportMove> moves;
}

/// One month of the monthly competition's ledger, for the export.
final class MonthlyExportMonth {
  const MonthlyExportMonth({
    required this.label,
    required this.monthPoints,
    required this.entries,
  });

  final String label;
  final int monthPoints;
  final List<PlayerPointEntry> entries;
}

/// One challenge room, for the export: a round a line.
final class FriendsExportRoom {
  const FriendsExportRoom({
    required this.room,
    required this.groupName,
    required this.rounds,
  });

  final String room;
  final String groupName;
  final List<H2hExportRound> rounds;
}

/// Everything ONE export of one player holds (NK429). No e-mail, no
/// phone, no token: the display name and the first 8 characters of the
/// id only (decision 4).
final class PlayerExportData {
  const PlayerExportData({
    required this.shortId,
    required this.displayName,
    required this.h2hMonths,
    required this.monthlyMonths,
    required this.rooms,
  });

  final String shortId;
  final String displayName;
  final List<H2hExportMonth> h2hMonths;
  final List<MonthlyExportMonth> monthlyMonths;
  final List<FriendsExportRoom> rooms;
}

/// Port: the one-player read behind the export, over the ports the
/// boards already read. `Ok((data, truncated))`: truncated true when the
/// [playerExportRowCap] cut a scope; the note is written INSIDE the
/// file, never only in the response.
///
/// [month] (a UTC first-day instant) keeps that month only; null keeps
/// every month (435). A challenge room belongs to the month it was made in.
abstract interface class PlayerExportSource {
  Future<Result<(PlayerExportData, bool)>> read({
    required UserId user,
    required bool h2h,
    required bool monthly,
    required bool friends,
    DateTime? month,
  });
}
