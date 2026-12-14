import 'package:domain/src/gamification/friend_duel_final.dart';
import 'package:domain/src/gamification/friend_duel_team.dart';
import 'package:domain/src/gamification/friend_duel_team_policy.dart';
import 'package:domain/src/gamification/h2h_league_policy.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

/// What one team made in one round: the sum of its players' round scores.
final class FriendDuelTeamRoundScore {
  /// Creates a round score.
  const FriendDuelTeamRoundScore({
    required this.teamId,
    required this.round,
    required this.points,
    required this.exactCount,
  });

  /// Whose round this is.
  final FriendDuelTeamId teamId;

  /// The round's number inside the room.
  final int round;

  /// The players' stored points of the round, added up.
  final int points;

  /// The players' exact scorelines of the round, added up.
  final int exactCount;
}

/// One settled round of one team.
final class FriendDuelTeamMatch {
  /// Creates a match.
  const FriendDuelTeamMatch({
    required this.round,
    required this.opponentId,
    required this.points,
    required this.opponentPoints,
    required this.result,
  });

  /// The round's number inside the room.
  final int round;

  /// The team faced.
  final FriendDuelTeamId opponentId;

  /// The team's points in the round.
  final int points;

  /// The opponent's points in the round.
  final int opponentPoints;

  /// What the round gave the team.
  final H2hMatchResult result;
}

/// One team's place in the room's table.
final class FriendDuelTeamStanding {
  /// Creates a standing.
  const FriendDuelTeamStanding({
    required this.teamId,
    required this.rank,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.pointsFor,
    required this.exactCount,
    required this.matches,
  });

  /// The team.
  final FriendDuelTeamId teamId;

  /// 1-based, distinct: the order is total.
  final int rank;

  /// Rounds won.
  final int won;

  /// Rounds drawn.
  final int drawn;

  /// Rounds lost.
  final int lost;

  /// The team's points over the settled rounds.
  final int pointsFor;

  /// The team's exact scorelines over the settled rounds.
  final int exactCount;

  /// The team's settled rounds, oldest first.
  final List<FriendDuelTeamMatch> matches;

  /// Three for a win, one for a draw.
  int get leaguePoints => won * 3 + drawn;
}

/// What one team brings to the final's decision.
final class FriendDuelTeamFinalist {
  /// Creates a finalist.
  const FriendDuelTeamFinalist({
    required this.teamId,
    required this.finalPoints,
    required this.roomCorrect,
    required this.tablePoints,
  });

  /// The team.
  final FriendDuelTeamId teamId;

  /// The team's points in the final's round.
  final int finalPoints;

  /// The team's right results over the whole room, the final included.
  final int roomCorrect;

  /// The team's total points in the table
  /// ([FriendDuelTeamStanding.pointsFor]).
  final int tablePoints;
}

/// Why a team final went the way it did, in the order the rules are read.
enum FriendDuelTeamFinalOutcome {
  /// More points in the final.
  points,

  /// Level: more right results over the room.
  correct,

  /// Still level: more total points in the table.
  total,

  /// Still level: the first place of the table.
  table,
}

/// The decision of a team room's final.
final class FriendDuelTeamFinalDecision {
  /// Creates a decision.
  const FriendDuelTeamFinalDecision({
    required this.winner,
    required this.outcome,
  });

  /// The champion team. A room always has one.
  final FriendDuelTeamId winner;

  /// Which rule decided it.
  final FriendDuelTeamFinalOutcome outcome;
}

/// The scoring of a team room (owner's decisions of 2026-12-11,
/// docs/handoff/friends-duels-plan.md section 16).
///
/// It adds up stored points; it never scores a prediction. The higher total
/// wins the round and equal totals draw: a player who did not predict adds
/// zero, with no walkover rule and no average.
abstract final class FriendDuelTeamScoring {
  /// Each team's total in each round that one of its players scored in.
  ///
  /// [rosters] names the team of every player of the room. A score of a
  /// player outside them counts for nobody.
  static List<FriendDuelTeamRoundScore> roundScores({
    required Map<UserId, FriendDuelTeamId> rosters,
    required List<H2hRoundScore> scores,
  }) {
    final totals = <(FriendDuelTeamId, int), (int, int)>{};
    for (final score in scores) {
      final teamId = rosters[score.userId];
      if (teamId == null) {
        continue;
      }
      final (points, exact) = totals[(teamId, score.round)] ?? (0, 0);
      totals[(teamId, score.round)] = (
        points + score.points,
        exact + score.exactCount,
      );
    }
    return List<FriendDuelTeamRoundScore>.unmodifiable([
      for (final MapEntry(key: (teamId, round), value: (points, exact))
          in totals.entries)
        FriendDuelTeamRoundScore(
          teamId: teamId,
          round: round,
          points: points,
          exactCount: exact,
        ),
    ]);
  }

  /// The table over [settledRounds], best first.
  ///
  /// [teams] are every team of the room, each with its drawn seat, and
  /// [turns] the room's secret order. A round number outside the round-robin
  /// (the final's) is ignored.
  ///
  /// Ties are broken as the head-to-head league breaks them: league points,
  /// total points, the meetings of the tied teams, exact scorelines, the
  /// earlier team, then the team id.
  static Result<List<FriendDuelTeamStanding>> table({
    required List<FriendDuelTeam> teams,
    required Map<UserId, FriendDuelTeamId> rosters,
    required Set<int> settledRounds,
    required List<H2hRoundScore> scores,
    List<int> turns = const <int>[],
  }) {
    final seats = [
      for (final team in teams)
        if (team.slot case final int slot)
          FriendDuelTeamSeat(teamId: team.id, slot: slot),
    ];
    final scheduled = FriendDuelTeamPolicy.schedule(seats: seats, turns: turns);
    if (scheduled is Err<List<FriendDuelTeamPairing>>) {
      return Result.err(scheduled.error);
    }
    final pairings = (scheduled as Ok<List<FriendDuelTeamPairing>>).value;
    // A team with no seat is left out of the schedule, not of the room.
    // NKtlg04cb: an odd room has no pairings, only its teams.
    final expected = teams.length.isEven
        ? teams.length * (teams.length - 1) ~/ 2
        : 0;
    if (seats.length != teams.length || pairings.length != expected) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.invalid_seats',
          'The seats of the room are not a complete draw.',
        ),
      );
    }

    final totals = <(FriendDuelTeamId, int), FriendDuelTeamRoundScore>{
      for (final score in roundScores(rosters: rosters, scores: scores))
        (score.teamId, score.round): score,
    };
    final tallies = <FriendDuelTeamId, _Tally>{
      for (final team in teams) team.id: _Tally(team),
    };
    for (final pairing in pairings) {
      if (!settledRounds.contains(pairing.round)) {
        continue;
      }
      final first = totals[(pairing.first, pairing.round)];
      final second = totals[(pairing.second, pairing.round)];
      tallies[pairing.first]!.add(pairing.round, pairing.second, first, second);
      tallies[pairing.second]!.add(pairing.round, pairing.first, second, first);
    }
    return Result.ok(_ranked(tallies.values.toList()));
  }

  /// The finalist of [standing]'s team: the [figures] of its players, added
  /// up.
  static FriendDuelTeamFinalist finalistOf({
    required FriendDuelTeamStanding standing,
    required Map<UserId, FriendDuelTeamId> rosters,
    required List<FriendDuelFinalist> figures,
  }) {
    var finalPoints = 0;
    var roomCorrect = 0;
    for (final figure in figures) {
      if (rosters[figure.userId] == standing.teamId) {
        finalPoints += figure.finalPoints;
        roomCorrect += figure.roomCorrect;
      }
    }
    return FriendDuelTeamFinalist(
      teamId: standing.teamId,
      finalPoints: finalPoints,
      roomCorrect: roomCorrect,
      tablePoints: standing.pointsFor,
    );
  }

  /// Decides the final between [first], the first of the table, and
  /// [second], the second (section 16, rule هـ).
  static Result<FriendDuelTeamFinalDecision> decideFinal({
    required FriendDuelTeamFinalist first,
    required FriendDuelTeamFinalist second,
  }) {
    if (first.teamId == second.teamId) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.final_same_team',
          'The final is played by two different teams.',
        ),
      );
    }
    final rules = <(FriendDuelTeamFinalOutcome, int, int)>[
      (
        FriendDuelTeamFinalOutcome.points,
        first.finalPoints,
        second.finalPoints,
      ),
      (
        FriendDuelTeamFinalOutcome.correct,
        first.roomCorrect,
        second.roomCorrect,
      ),
      (FriendDuelTeamFinalOutcome.total, first.tablePoints, second.tablePoints),
    ];
    for (final (outcome, mine, theirs) in rules) {
      if (mine != theirs) {
        return Result.ok(
          FriendDuelTeamFinalDecision(
            winner: mine > theirs ? first.teamId : second.teamId,
            outcome: outcome,
          ),
        );
      }
    }
    return Result.ok(
      FriendDuelTeamFinalDecision(
        winner: first.teamId,
        outcome: FriendDuelTeamFinalOutcome.table,
      ),
    );
  }

  static List<FriendDuelTeamStanding> _ranked(List<_Tally> tallies) {
    int level(_Tally a, _Tally b) {
      final byLeague = b.leaguePoints.compareTo(a.leaguePoints);
      return byLeague != 0 ? byLeague : b.pointsFor.compareTo(a.pointsFor);
    }

    tallies.sort(level);
    final ordered = <_Tally>[];
    var start = 0;
    while (start < tallies.length) {
      var end = start + 1;
      while (end < tallies.length && level(tallies[start], tallies[end]) == 0) {
        end++;
      }
      final block = tallies.sublist(start, end);
      final tied = <FriendDuelTeamId>{for (final t in block) t.team.id};
      block.sort((a, b) {
        final byMeetings = b
            .pointsAgainst(tied)
            .compareTo(a.pointsAgainst(tied));
        if (byMeetings != 0) {
          return byMeetings;
        }
        final byExact = b.exactCount.compareTo(a.exactCount);
        if (byExact != 0) {
          return byExact;
        }
        final byAge = a.team.createdAt.compareTo(b.team.createdAt);
        return byAge != 0 ? byAge : a.team.id.value.compareTo(b.team.id.value);
      });
      ordered.addAll(block);
      start = end;
    }
    return List<FriendDuelTeamStanding>.unmodifiable([
      for (var i = 0; i < ordered.length; i++) ordered[i].standing(i + 1),
    ]);
  }
}

/// A team's running totals while [FriendDuelTeamScoring.table] walks the
/// pairings.
final class _Tally {
  _Tally(this.team);

  final FriendDuelTeam team;
  int won = 0;
  int drawn = 0;
  int lost = 0;
  int pointsFor = 0;
  int exactCount = 0;
  final List<FriendDuelTeamMatch> matches = <FriendDuelTeamMatch>[];

  int get leaguePoints => won * 3 + drawn;

  void add(
    int round,
    FriendDuelTeamId opponentId,
    FriendDuelTeamRoundScore? mine,
    FriendDuelTeamRoundScore? theirs,
  ) {
    final points = mine?.points ?? 0;
    final opponentPoints = theirs?.points ?? 0;
    final H2hMatchResult result;
    if (points > opponentPoints) {
      result = H2hMatchResult.win;
      won++;
    } else if (points < opponentPoints) {
      result = H2hMatchResult.loss;
      lost++;
    } else {
      result = H2hMatchResult.draw;
      drawn++;
    }
    pointsFor += points;
    exactCount += mine?.exactCount ?? 0;
    matches.add(
      FriendDuelTeamMatch(
        round: round,
        opponentId: opponentId,
        points: points,
        opponentPoints: opponentPoints,
        result: result,
      ),
    );
  }

  /// League points taken from the teams in [tied].
  int pointsAgainst(Set<FriendDuelTeamId> tied) {
    var points = 0;
    for (final match in matches) {
      if (tied.contains(match.opponentId)) {
        points += match.result.leaguePoints;
      }
    }
    return points;
  }

  FriendDuelTeamStanding standing(int rank) => FriendDuelTeamStanding(
    teamId: team.id,
    rank: rank,
    won: won,
    drawn: drawn,
    lost: lost,
    pointsFor: pointsFor,
    exactCount: exactCount,
    matches: List<FriendDuelTeamMatch>.unmodifiable(matches),
  );
}
