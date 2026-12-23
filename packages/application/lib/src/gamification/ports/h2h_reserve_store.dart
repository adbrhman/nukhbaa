import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Port for the reserves of the head-to-head league, from January 2027
/// (migrations 0251 to 0253): who the month's reserves are, and the moves
/// that brought one of them into a seat.
///
/// Backed by `PostgresH2hReserveStore`. It stores and reads; who is called
/// up is `H2hJanuaryPlanner`, in Dart.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class H2hReserveStore {
  /// The reserves of the month opened by [monthStart], in the owner's order
  /// (the order he added them).
  Future<Result<List<UserId>>> reservesOf(DateTime monthStart);

  /// Every reserve move of the month, oldest first.
  Future<Result<List<H2hReserveMove>>> movesOf(DateTime monthStart);

  /// Stores a move and logs it in the admin log, in one transaction. A move
  /// the database refuses is an [ErrorKind.invariant] error with code
  /// `h2h.move_refused`.
  Future<Result<void>> recordMove({
    required H2hReserveMove move,
    required String logId,
  });
}

/// A reserve taking a seat (one row of `gamification.h2h_reserve_moves`).
final class H2hReserveMove {
  /// Creates a move.
  const H2hReserveMove({
    required this.id,
    required this.monthStart,
    required this.fromRound,
    required this.outUser,
    required this.inUser,
    required this.leagueId,
    required this.slot,
    required this.landing,
    required this.absentRounds,
    required this.createdAt,
  });

  /// The move's id.
  final String id;

  /// The first day of its month, as a UTC midnight.
  final DateTime monthStart;

  /// The first round played in the new seats.
  final int fromRound;

  /// The player who goes down.
  final UserId outUser;

  /// The reserve who takes his seat.
  final UserId inUser;

  /// The group of that seat.
  final H2hLeagueId leagueId;

  /// The seat's slot.
  final int slot;

  /// The vacant seat [outUser] takes, or null when he takes none.
  final ({H2hLeagueId leagueId, int slot})? landing;

  /// The rounds [outUser] missed: (month, round number).
  final List<({DateTime month, int round})> absentRounds;

  /// When it was stored.
  final DateTime createdAt;
}
