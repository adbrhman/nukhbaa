/// One round's absence moves, from January 2027 (NK447c, season plan).
///
/// In groups 1 to 16 a player who missed the opening round is replaced by one
/// of the reserves, and when they run out by a substitute from past group 16.
/// A player who missed two rounds in a row is replaced from past group 16
/// only. Past group 16 the same rules apply and the substitute comes from the
/// groups after his; in the last group he stays.
///
/// Pure: no clock, no database.
library;

import 'package:domain/src/gamification/h2h_absence_policy.dart';
import 'package:domain/src/gamification/h2h_elite_carry.dart';
import 'package:domain/src/gamification/h2h_january_absence_policy.dart';
import 'package:domain/src/gamification/h2h_january_substitutes.dart';
import 'package:domain/src/gamification/h2h_league_id.dart';
import 'package:domain/src/identity/user_id.dart';

// NK447c_new
/// A seat past group 16 that nobody holds.
final class H2hVacantSeat {
  /// Creates a vacant seat.
  const H2hVacantSeat({
    required this.leagueId,
    required this.groupNumber,
    required this.slot,
  });

  /// The group.
  final H2hLeagueId leagueId;

  /// Its number, as players see it.
  final int groupNumber;

  /// The seat's slot.
  final int slot;
}

/// A player who goes down and the one who takes his seat.
final class H2hJanuaryMove {
  /// Creates a move.
  const H2hJanuaryMove({
    required this.verdict,
    required this.out,
    required this.topSeat,
    required this.substitute,
    required this.substituteSeat,
    required this.downLeagueId,
    required this.downSlot,
    required this.absentRounds,
  });

  /// `relegateOpening` or `relegate`.
  final H2hJanuaryVerdict verdict;

  /// The player who goes down.
  final UserId out;

  /// The seat he leaves to [substitute].
  final H2hHeldSeat topSeat;

  /// The player who comes up.
  final UserId substitute;

  /// The seat the substitute leaves, or null for a reserve, who held none.
  final H2hHeldSeat? substituteSeat;

  /// The group [out] goes to.
  final H2hLeagueId downLeagueId;

  /// His slot there, or null for a new seat at the end of the last group.
  final int? downSlot;

  /// The missed rounds that led to the move.
  final List<H2hCountedRound> absentRounds;
}

/// A player to warn: he missed the latest counted round.
final class H2hJanuaryWarning {
  /// Creates a warning.
  const H2hJanuaryWarning({required this.seat, required this.round});

  /// His seat.
  final H2hHeldSeat seat;

  /// The round he missed.
  final H2hCountedRound round;
}

/// What the January rules do after the counted rounds so far.
final class H2hJanuaryPlan {
  /// Creates a plan.
  const H2hJanuaryPlan({
    required this.moves,
    required this.warnings,
    required this.unfilled,
  });

  /// Nothing to do.
  static const H2hJanuaryPlan empty = H2hJanuaryPlan(
    moves: <H2hJanuaryMove>[],
    warnings: <H2hJanuaryWarning>[],
    unfilled: <H2hUnfilledRelegation>[],
  );

  /// The moves, opening-round absences first.
  final List<H2hJanuaryMove> moves;

  /// The players to warn.
  final List<H2hJanuaryWarning> warnings;

  /// Players due to go down with nobody to take the seat: they stay, and are
  /// tried again.
  final List<H2hUnfilledRelegation> unfilled;
}

/// Plans the January 2027 moves.
final class H2hJanuaryPlanner {
  const H2hJanuaryPlanner._();

  /// The moves and warnings for [groups] (every group that plays, with the
  /// seats held now).
  ///
  /// [reserves] are the reserve players in the owner's order. [vacant] are
  /// the empty seats past group 16. [alreadyOut] went down this month: never
  /// again, and never up. [alreadyIn] came up this month: not twice, though
  /// the rules still apply to them. [wouldRepeat] passes over a substitute
  /// whose seat would give the player going down an opponent he met already.
  static H2hJanuaryPlan plan({
    required List<H2hAbsenceGroup> groups,
    required List<H2hVacantSeat> vacant,
    required List<UserId> reserves,
    required List<H2hCountedRound> counted,
    required DateTime monthStart,
    required Map<UserId, H2hCommitment> december,
    required Set<UserId> alreadyOut,
    required Set<UserId> alreadyIn,
    required bool Function(UserId relegated, H2hHeldSeat seat) wouldRepeat,
  }) {
    if (!H2hJanuaryAbsencePolicy.appliesTo(monthStart)) {
      return H2hJanuaryPlan.empty;
    }
    final ordered = List<H2hAbsenceGroup>.of(groups)
      ..sort((a, b) => a.number.compareTo(b.number));

    final numberOf = <H2hLeagueId, int>{
      for (final group in ordered) group.leagueId: group.number,
    };
    final opening = <(H2hHeldSeat, H2hJanuaryAbsence)>[];
    final streak = <(H2hHeldSeat, H2hJanuaryAbsence)>[];
    final lowerOpening = <(H2hHeldSeat, H2hJanuaryAbsence)>[];
    final lowerStreak = <(H2hHeldSeat, H2hJanuaryAbsence)>[];
    final warnings = <H2hJanuaryWarning>[];
    for (final group in ordered) {
      final top = H2hJanuaryAbsencePolicy.isTopGroup(group.number);
      final seats = List<H2hHeldSeat>.of(group.seats)
        ..sort((a, b) => a.slot.compareTo(b.slot));
      for (final seat in seats) {
        if (alreadyOut.contains(seat.userId)) {
          continue;
        }
        final absence = H2hJanuaryAbsencePolicy.absenceOf(
          seat: seat,
          counted: counted,
          monthStart: monthStart,
        );
        switch (absence.verdict) {
          case H2hJanuaryVerdict.none:
            break;
          case H2hJanuaryVerdict.warn:
            warnings.add(
              H2hJanuaryWarning(seat: seat, round: absence.absentRounds.last),
            );
          case H2hJanuaryVerdict.relegateOpening:
            (top ? opening : lowerOpening).add((seat, absence));
          case H2hJanuaryVerdict.relegate:
            (top ? streak : lowerStreak).add((seat, absence));
        }
      }
    }

    final due = <(H2hHeldSeat, H2hJanuaryAbsence)>[
      ...opening,
      ...streak,
      ...lowerOpening,
      ...lowerStreak,
    ];
    final taken = <UserId>{...alreadyOut, ...alreadyIn};
    final substitutes = H2hJanuarySubstitutes.rank(
      groups: ordered,
      counted: counted,
      monthStart: monthStart,
      december: december,
      // A player who is due to go down never comes up.
      excluded: {...taken, ...reserves, for (final (s, _) in due) s.userId},
    );
    final firstDay = H2hJanuarySubstitutes.firstDayOf(counted, monthStart);
    final readyReserves = <UserId>[
      if (firstDay != null)
        for (final reserve in reserves)
          if (!taken.contains(reserve) && firstDay.present.contains(reserve))
            reserve,
    ];
    final free =
        <H2hVacantSeat>[
          for (final seat in vacant)
            if (seat.groupNumber > H2hJanuaryAbsencePolicy.lastTopGroup) seat,
        ]..sort((a, b) {
          final byGroup = a.groupNumber.compareTo(b.groupNumber);
          return byGroup != 0 ? byGroup : a.slot.compareTo(b.slot);
        });
    H2hLeagueId? lastGroup;
    for (final group in ordered) {
      if (group.number > H2hJanuaryAbsencePolicy.lastTopGroup) {
        lastGroup = group.leagueId;
      }
    }

    final moves = <H2hJanuaryMove>[];
    final unfilled = <H2hUnfilledRelegation>[];
    for (final (seat, absence) in due) {
      final number = numberOf[seat.leagueId] ?? 0;
      final top = H2hJanuaryAbsencePolicy.isTopGroup(number);
      final downGroup = free.isEmpty ? lastGroup : free.first.leagueId;
      if (top &&
          absence.verdict == H2hJanuaryVerdict.relegateOpening &&
          readyReserves.isNotEmpty &&
          downGroup != null) {
        final downSlot = free.isEmpty ? null : free.removeAt(0).slot;
        moves.add(
          H2hJanuaryMove(
            verdict: absence.verdict,
            out: seat.userId,
            topSeat: seat,
            substitute: readyReserves.removeAt(0),
            substituteSeat: null,
            downLeagueId: downGroup,
            downSlot: downSlot,
            absentRounds: absence.absentRounds,
          ),
        );
        continue;
      }
      H2hHeldSeat? chosen;
      for (final candidate in substitutes) {
        if (!taken.contains(candidate.userId) &&
            (numberOf[candidate.leagueId] ?? 0) > number &&
            !wouldRepeat(seat.userId, candidate)) {
          chosen = candidate;
          break;
        }
      }
      if (chosen == null) {
        // The last group has nobody below it: its absentee simply stays.
        if (!top &&
            !ordered.any((g) => g.number > number && g.seats.isNotEmpty)) {
          continue;
        }
        unfilled.add(H2hUnfilledRelegation(out: seat.userId, eliteSeat: seat));
        continue;
      }
      taken.add(chosen.userId);
      moves.add(
        H2hJanuaryMove(
          verdict: absence.verdict,
          out: seat.userId,
          topSeat: seat,
          substitute: chosen.userId,
          substituteSeat: chosen,
          downLeagueId: chosen.leagueId,
          downSlot: chosen.slot,
          absentRounds: absence.absentRounds,
        ),
      );
    }
    return H2hJanuaryPlan(
      moves: List<H2hJanuaryMove>.unmodifiable(moves),
      warnings: List<H2hJanuaryWarning>.unmodifiable(warnings),
      unfilled: List<H2hUnfilledRelegation>.unmodifiable(unfilled),
    );
  }
}
