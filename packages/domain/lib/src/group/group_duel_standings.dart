import 'package:domain/src/group/group_duel_outcome_policy.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

// NKsqd08c4a
/// One duel that was played, as the standings count it.
final class GroupDuelMeeting {
  /// Creates a meeting.
  const GroupDuelMeeting({
    required this.first,
    required this.second,
    required this.firstPoints,
    required this.secondPoints,
    required this.result,
  });

  /// The member listed first.
  final UserId first;

  /// The member listed second.
  final UserId second;

  /// The first member's points that day.
  final int firstPoints;

  /// The second member's points that day.
  final int secondPoints;

  /// How the duel ended, as stored; it must agree with the points.
  final GroupDuelResult result;
}

/// One member's line in the standings of a cycle.
final class GroupDuelStandingRow {
  /// Creates a line of the standings.
  const GroupDuelStandingRow({
    required this.userId,
    required this.rank,
    required this.played,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.pointsFor,
    required this.leaguePoints,
  });

  /// The member.
  final UserId userId;

  /// The 1-based place; members level on every ordering key share a place,
  /// and the next place after them is skipped (1, 1, 3).
  final int rank;

  /// How many duels the member played in the cycle.
  final int played;

  /// How many of them the member won.
  final int wins;

  /// How many of them were level.
  final int draws;

  /// How many of them the member lost.
  final int losses;

  /// The member's daily points added up over the cycle's duels.
  final int pointsFor;

  /// The league points: 3 for a win, 1 for a draw, 0 for a loss.
  final int leaguePoints;
}

/// The standings of one cycle of a `duels` group (owner's decisions of
/// 2026-12-15, docs/handoff/two-leg-duels-plan.md section 6b).
///
/// Every member of the cycle's frozen roster has a line, even one who never
/// played (a member who rests, or whose days are not written yet). The order
/// is: more league points, then more wins, then more daily points over the
/// cycle; members level on all three share a place and are listed by user id,
/// so the same input always gives the same list.
///
/// The league points are counted from the stored results with
/// `GroupDuelOutcomePolicy`; nothing is stored for them, so the standings can
/// never disagree with the duels they come from.
abstract final class GroupDuelStandings {
  /// The standings of the cycle with [roster], counting [meetings].
  ///
  /// A member listed twice in [roster], a meeting of a member with themselves
  /// or with someone outside [roster], negative points, and a stored result
  /// that disagrees with the points are refused, because each means the
  /// stored duels are not the ones the cycle wrote.
  static Result<List<GroupDuelStandingRow>> of({
    required List<UserId> roster,
    required List<GroupDuelMeeting> meetings,
  }) {
    if (roster.toSet().length != roster.length) {
      return const Result.err(
        AppError.invariant(
          'group_duel.duplicate_member',
          'A member is listed twice.',
        ),
      );
    }

    final tallies = <String, _Tally>{
      for (final member in roster) member.value: _Tally(member),
    };
    for (final meeting in meetings) {
      if (meeting.first.value == meeting.second.value) {
        return const Result.err(
          AppError.invariant(
            'group_duel.self_duel',
            'A member cannot face themselves.',
          ),
        );
      }
      final firstTally = tallies[meeting.first.value];
      final secondTally = tallies[meeting.second.value];
      if (firstTally == null || secondTally == null) {
        return const Result.err(
          AppError.invariant(
            'group_duel.not_in_roster',
            'A duel names a member who is not in the cycle roster.',
          ),
        );
      }
      final decided = GroupDuelOutcomePolicy.decide(
        firstPoints: meeting.firstPoints,
        secondPoints: meeting.secondPoints,
      );
      if (decided is Err<GroupDuelResult>) {
        return Result.err(decided.error);
      }
      if ((decided as Ok<GroupDuelResult>).value != meeting.result) {
        return const Result.err(
          AppError.invariant(
            'group_duel.result_mismatch',
            'The stored result does not agree with the points.',
          ),
        );
      }
      firstTally.add(
        points: meeting.firstPoints,
        result: meeting.result,
        first: true,
      );
      secondTally.add(
        points: meeting.secondPoints,
        result: meeting.result,
        first: false,
      );
    }

    final ordered = tallies.values.toList()..sort(_compare);
    final rows = <GroupDuelStandingRow>[];
    for (var index = 0; index < ordered.length; index++) {
      final tally = ordered[index];
      final rank = index > 0 && _level(ordered[index - 1], tally)
          ? rows[index - 1].rank
          : index + 1;
      rows.add(
        GroupDuelStandingRow(
          userId: tally.userId,
          rank: rank,
          played: tally.played,
          wins: tally.wins,
          draws: tally.draws,
          losses: tally.losses,
          pointsFor: tally.pointsFor,
          leaguePoints: tally.leaguePoints,
        ),
      );
    }
    return Result.ok(List<GroupDuelStandingRow>.unmodifiable(rows));
  }

  /// Better first: league points, then wins, then daily points, then user id
  /// so the order never depends on the roster's order.
  static int _compare(_Tally a, _Tally b) {
    final byLeague = b.leaguePoints.compareTo(a.leaguePoints);
    if (byLeague != 0) {
      return byLeague;
    }
    final byWins = b.wins.compareTo(a.wins);
    if (byWins != 0) {
      return byWins;
    }
    final byPoints = b.pointsFor.compareTo(a.pointsFor);
    if (byPoints != 0) {
      return byPoints;
    }
    return a.userId.value.compareTo(b.userId.value);
  }

  /// Whether two members are level on every ordering key and so share a place.
  static bool _level(_Tally a, _Tally b) =>
      a.leaguePoints == b.leaguePoints &&
      a.wins == b.wins &&
      a.pointsFor == b.pointsFor;
}

/// What one member has collected so far while the duels are counted.
final class _Tally {
  _Tally(this.userId);

  final UserId userId;
  int played = 0;
  int wins = 0;
  int draws = 0;
  int losses = 0;
  int pointsFor = 0;
  int leaguePoints = 0;

  void add({
    required int points,
    required GroupDuelResult result,
    required bool first,
  }) {
    played++;
    pointsFor += points;
    leaguePoints += GroupDuelOutcomePolicy.leaguePoints(result, first: first);
    final won = first
        ? result == GroupDuelResult.firstWins
        : result == GroupDuelResult.secondWins;
    if (result == GroupDuelResult.draw) {
      draws++;
    } else if (won) {
      wins++;
    } else {
      losses++;
    }
  }
}
