/// Who may come up from the groups after 16 when a player of the top groups
/// goes down for absence, from January 2027 (NK447b, owner's decisions in
/// `docs/handoff/absence-relegation-plan.md`).
///
/// A substitute predicted the last day played before the swap. The order among them is
/// their December commitment, then exact scorelines, then right outcomes
/// ([H2hEliteCarry.compareCommitment]).
///
/// Pure: no clock, no database.
library;

import 'package:domain/src/gamification/h2h_absence_policy.dart';
import 'package:domain/src/gamification/h2h_elite_carry.dart';
import 'package:domain/src/gamification/h2h_january_absence_policy.dart';
import 'package:domain/src/identity/user_id.dart';

// NK447b_new
/// The substitutes of the January 2027 rules.
final class H2hJanuarySubstitutes {
  const H2hJanuarySubstitutes._();

  /// The month's latest counted round in [counted], or null when none is
  /// counted yet: excused and void rounds are left out by the caller.
  static H2hCountedRound? lastDayOf(
    List<H2hCountedRound> counted,
    DateTime monthStart,
  ) {
    H2hCountedRound? last;
    for (final round in counted) {
      if (round.monthStart.year == monthStart.year &&
          round.monthStart.month == monthStart.month &&
          (last == null || round.number > last.number)) {
        last = round;
      }
    }
    return last;
  }

  /// The seats past group 16 whose holders may come up, best first; empty
  /// while no round of the month is counted.
  ///
  /// [december] is each player's December record; a player without one comes
  /// last. [excluded] are the players already moved or chosen.
  static List<H2hHeldSeat> rank({
    required List<H2hAbsenceGroup> groups,
    required List<H2hCountedRound> counted,
    required DateTime monthStart,
    required Map<UserId, H2hCommitment> december,
    required Set<UserId> excluded,
  }) {
    final lastDay = lastDayOf(counted, monthStart);
    if (lastDay == null) {
      return const <H2hHeldSeat>[];
    }
    final eligible = <H2hHeldSeat>[
      for (final group in groups)
        if (group.number > H2hJanuaryAbsencePolicy.lastTopGroup)
          for (final seat in group.seats)
            if (!excluded.contains(seat.userId) &&
                lastDay.present.contains(seat.userId))
              seat,
    ];
    eligible.sort(
      (a, b) => H2hEliteCarry.compareCommitment(a.userId, b.userId, december),
    );
    return List<H2hHeldSeat>.unmodifiable(eligible);
  }
}
