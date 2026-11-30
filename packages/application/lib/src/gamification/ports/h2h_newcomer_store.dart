import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Port for the new players of the head-to-head league (NK277, migration
/// 0213; NK388, migration 0229; December 2026 on).
///
/// Backed by `PostgresH2hNewcomerStore`. It stores and finds; who joins,
/// where and from which round is `SeatH2hNewcomers`. NK388 (owner,
/// 2026-11-30): a new player, or a player back from absence, takes a seat
/// of a group that plays, from the first round that has not started; there
/// is no waiting group. The database refuses a seat that is held, a player
/// seated twice, a waiting group, and a round that has started: every such
/// refusal is the invariant `h2h.newcomer_refused`, and a freeze by the
/// owner (`supabase/queries/h2h_newcomers_freeze.sql`) is
/// `h2h.newcomers_frozen`.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class H2hNewcomerStore {
  /// The players who should join the month opened by [monthStart] now,
  /// first prediction first: a prediction made since the month was drawn,
  /// on a real match, no seat in the month, and an account neither
  /// suspended nor hidden; and a player who left his seat for absence and
  /// predicted again since.
  Future<Result<List<UserId>>> newcomersOf(DateTime monthStart);

  /// The seat [userId] takes next in [monthStart]: the oldest seat an
  /// absent player left that nobody holds, else the lowest free seat of
  /// the last extra group that plays; never in a group he held a seat in
  /// this month (a player back from absence comes back to another group,
  /// so no group reads him twice); null when no such seat is free.
  Future<Result<H2hOpenSeat?>> openSeatOf(DateTime monthStart, UserId userId);

  /// The group index the month's next extra group takes.
  Future<Result<int>> nextExtraIndexOf(DateTime monthStart);

  /// Opens the extra group [leagueId] at [groupIndex], twenty seats, with
  /// its secret order of the turns, in one transaction. It plays at once:
  /// its players are seated with [seatLate].
  Future<Result<void>> openGroup({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required int groupIndex,
  });

  /// Seats [userId] at [slot] of [leagueId] from round [fromRound]: as a
  /// new player, or back from absence when he left a seat this month.
  Future<Result<void>> seatLate({
    required DateTime monthStart,
    required H2hLeagueId leagueId,
    required UserId userId,
    required int slot,
    required int fromRound,
  });
}

/// A seat nobody holds in a group that plays (NK388).
final class H2hOpenSeat {
  /// Creates an open seat.
  const H2hOpenSeat({required this.leagueId, required this.slot});

  /// The group.
  final H2hLeagueId leagueId;

  /// The seat.
  final int slot;
}
