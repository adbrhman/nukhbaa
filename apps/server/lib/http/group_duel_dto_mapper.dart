import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';

// NKsqd08e
/// Projects the daily duels of a `duels` group (sqd08e) onto their versioned
/// wire shapes (API ADR §4): a written day and the standings of a cycle, in
/// one place, so both routes shape every field identically.
///
/// Integrity boundary (Axioms 2/5): the points and the results are echoed
/// exactly as `GroupDuelStore` wrote them when the day was decided; nothing
/// here is client-writable and nothing is worked out again, so the wire can
/// never disagree with the days it came from. Names are decoration the
/// roster supplied: a member who left the group keeps their line or their
/// duel but has no name, and the name fields are then absent.

/// The Riyadh day [day] (a UTC midnight carrying that day) as `YYYY-MM-DD`,
/// the shape the route takes and the store writes.
String duelDayKey(DateTime day) {
  final String year = day.year.toString().padLeft(4, '0');
  final String month = day.month.toString().padLeft(2, '0');
  final String date = day.day.toString().padLeft(2, '0');
  return '$year-$month-$date';
}

/// The stored token of [result], as migration 0245 keeps it.
String duelResultToken(GroupDuelResult result) => switch (result) {
  GroupDuelResult.firstWins => GroupDuelDayPairDto.resultFirstWins,
  GroupDuelResult.secondWins => GroupDuelDayPairDto.resultSecondWins,
  GroupDuelResult.draw => GroupDuelDayPairDto.resultDraw,
};

/// Projects a written day ([GroupDuelDayView]) onto [GroupDuelDayDto].
GroupDuelDayDto duelDayToDto(GroupDuelDayView day) {
  return GroupDuelDayDto(
    cycleNo: day.cycleNo,
    rosterSize: day.rosterSize,
    day: duelDayKey(day.day),
    // NKsqd10n2
    status: switch (day.status) {
      GroupDuelDayStatus.settled => GroupDuelDayDto.statusSettled,
      GroupDuelDayStatus.cancelled => GroupDuelDayDto.statusCancelled,
      null => GroupDuelDayDto.statusUpcoming,
    },
    dayNo: day.dayNo,
    resting: day.resting?.value,
    restingName: day.restingName,
    duels: <GroupDuelDayPairDto>[
      for (final GroupDuelDayDuelView duel in day.duels)
        GroupDuelDayPairDto(
          first: duel.first.value,
          firstName: duel.firstName,
          firstPoints: duel.firstPoints,
          second: duel.second.value,
          secondName: duel.secondName,
          secondPoints: duel.secondPoints,
          result: duelResultToken(duel.result),
        ),
    ],
  );
}

/// The token of [outcome], as the wire carries it.
String duelOutcomeToken(GroupDuelLastOutcome outcome) => switch (outcome) {
  GroupDuelLastOutcome.win => GroupDuelLastDuelDto.outcomeWin,
  GroupDuelLastOutcome.draw => GroupDuelLastDuelDto.outcomeDraw,
  GroupDuelLastOutcome.loss => GroupDuelLastDuelDto.outcomeLoss,
};

/// Projects a member's latest duel onto [GroupDuelLastDuelDto]; a member who
/// has played none stays null.
GroupDuelLastDuelDto? duelLastDuelToDto(GroupDuelLastDuelView? duel) {
  if (duel == null) {
    return null;
  }
  return GroupDuelLastDuelDto(
    opponentId: duel.opponentId.value,
    opponentName: duel.opponentName,
    outcome: duelOutcomeToken(duel.outcome),
    ownPoints: duel.ownPoints,
    opponentPoints: duel.opponentPoints,
  );
}

/// Projects the standings of a cycle ([GroupDuelStandingsView]) onto
/// [GroupDuelStandingsDto].
GroupDuelStandingsDto duelStandingsToDto(GroupDuelStandingsView standings) {
  return GroupDuelStandingsDto(
    cycleNo: standings.cycleNo,
    startsOn: duelDayKey(standings.startsOn),
    daysInCycle: standings.daysInCycle,
    settledDays: standings.settledDays,
    isComplete: standings.isComplete,
    rows: <GroupDuelStandingRowDto>[
      for (final GroupDuelStandingRowView row in standings.rows)
        GroupDuelStandingRowDto(
          userId: row.userId.value,
          name: row.name,
          rank: row.rank,
          played: row.played,
          wins: row.wins,
          draws: row.draws,
          losses: row.losses,
          pointsFor: row.pointsFor,
          leaguePoints: row.leaguePoints,
          lastDuel: duelLastDuelToDto(row.lastDuel),
        ),
    ],
  );
}
