import 'package:domain/src/gamification/friend_duel_team.dart';
import 'package:domain/src/gamification/friend_duel_team_policy.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

// NKtlg10c1
/// The automatic distribution of the players of a team room
/// (docs/handoff/two-leg-duels-plan.md: the organizer places the players by
/// hand, or asks for this).
///
/// Every leader stays in their own team. The other players are taken from
/// the most points down, and each joins the team of the least total that
/// still has a place. Head counts of the teams differ by one at most.
abstract final class FriendDuelDistributionPolicy {
  /// The players of each team, its leader first.
  ///
  /// [leaders] holds one leader per team, in the order the teams are listed.
  /// [players] are the players who lead no team; [points] are the month
  /// points (no entry is 0). The order of [players] does not matter.
  static Result<Map<FriendDuelTeamId, List<UserId>>> distribute({
    required Map<FriendDuelTeamId, UserId> leaders,
    required List<UserId> players,
    required Map<UserId, int> points,
    required int teamSize,
  }) {
    final everyone = <UserId>[...leaders.values, ...players];
    if (!FriendDuelTeamPolicy.isValidTeamCount(leaders.length) ||
        !FriendDuelTeamPolicy.isValidTeamSize(teamSize) ||
        everyone.toSet().length != everyone.length ||
        everyone.length > leaders.length * teamSize ||
        everyone.any((player) => (points[player] ?? 0) < 0)) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.invalid_distribution',
          'The players cannot be distributed over these teams.',
        ),
      );
    }

    final ordered = List<UserId>.of(players)
      ..sort((a, b) {
        final byPoints = (points[b] ?? 0).compareTo(points[a] ?? 0);
        return byPoints != 0 ? byPoints : a.value.compareTo(b.value);
      });
    final teams = leaders.keys.toList();
    final squads = <FriendDuelTeamId, List<UserId>>{
      for (final team in teams) team: [leaders[team]!],
    };
    final totals = <FriendDuelTeamId, int>{
      for (final team in teams) team: points[leaders[team]] ?? 0,
    };
    final base = everyone.length ~/ teams.length;
    var extras = everyone.length % teams.length;

    for (final player in ordered) {
      FriendDuelTeamId? chosen;
      for (final team in teams) {
        final count = squads[team]!.length;
        if (count > base || (count == base && extras == 0)) {
          continue;
        }
        if (chosen == null ||
            totals[team]! < totals[chosen]! ||
            (totals[team] == totals[chosen] &&
                count < squads[chosen]!.length)) {
          chosen = team;
        }
      }
      final team = chosen!;
      if (squads[team]!.length == base) {
        extras--;
      }
      squads[team]!.add(player);
      totals[team] = totals[team]! + (points[player] ?? 0);
    }

    return Result.ok(
      Map<FriendDuelTeamId, List<UserId>>.unmodifiable({
        for (final team in teams)
          team: List<UserId>.unmodifiable(squads[team]!),
      }),
    );
  }
}
