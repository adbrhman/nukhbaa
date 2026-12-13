import 'package:application/src/gamification/ports/h2h_round_fixture_reader.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Read port for the fixtures of one round of a friend duel room and the
/// picks of its players on them (docs/handoff/friends-duels-plan.md, fdl26b).
///
/// Backed by `PostgresFriendDuelPickReader` (fdl26b2). It reads; it decides
/// nothing and scores nothing. Round `round` of a room is the one the
/// `FriendDuelSheetReader` maps: the n-th public round that counts for the
/// room, the final being `size`. A locked round's fixtures are its frozen
/// list; an unlocked round's are the visible, non-test fixtures of its day as
/// they stand now. A fixture that left the round's day, was hidden or is a
/// test fixture is returned with [H2hRoundFixture.counted] false. A round
/// that does not exist yet has no fixture.
///
/// **The opponent's pick is the server's to withhold.** The adapter returns
/// the pick of [reader] always, and the pick of [opponent] only for a
/// fixture whose kickoff is at or before `nowUtc` (the server clock the
/// caller passes); a fixture with no kickoff withholds it, and so does a
/// null [opponent]. The use-case checks the same rule again before anything
/// leaves it.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class FriendDuelPickReader {
  /// The fixtures of round [round] of the approved room [duel], by kickoff,
  /// with the picks of [reader] and, for fixtures already kicked off at
  /// [nowUtc], of [opponent].
  Future<Result<List<H2hRoundFixture>>> fixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required UserId? opponent,
    required DateTime nowUtc,
  });

  // NKtmd09d6a
  /// The fixtures of round [round] of the approved TEAM room [duel], by
  /// kickoff, with the pick of [reader] and, for a fixture already kicked off
  /// at [nowUtc], the picks of the players in [others]: his teammates and the
  /// players of the opposing team, as the use-case chose them.
  ///
  /// **Secrecy is per fixture.** The reader's own pick always comes; another
  /// player's only for a fixture whose kickoff is at or before [nowUtc], and a
  /// fixture with no kickoff withholds them. The reader is never part of the
  /// result's `others`. The use-case checks the same rule again before
  /// anything leaves it.
  Future<Result<List<FriendDuelTeamFixture>>> teamFixturesOf({
    required FriendDuel duel,
    required int round,
    required UserId reader,
    required List<UserId> others,
    required DateTime nowUtc,
  });
}

// NKtmd09d6a
/// One fixture of a round of a team room as
/// [FriendDuelPickReader.teamFixturesOf] found it.
final class FriendDuelTeamFixture {
  /// Creates a fixture line.
  const FriendDuelTeamFixture({
    required this.fixtureId,
    required this.homeTeam,
    required this.awayTeam,
    required this.homeTeamId,
    required this.awayTeamId,
    required this.kickoffAt,
    required this.counted,
    required this.homeGoals,
    required this.awayGoals,
    required this.mine,
    required this.others,
  });

  /// The fixture (UUID string).
  final String fixtureId;

  /// The home team's name.
  final String homeTeam;

  /// The away team's name.
  final String awayTeam;

  /// The home team's catalogue id, when known.
  final String? homeTeamId;

  /// The away team's catalogue id, when known.
  final String? awayTeamId;

  /// The kickoff (UTC), or null when none is registered.
  final DateTime? kickoffAt;

  /// Whether the fixture still counts for the round.
  final bool counted;

  /// The recorded home goals, or null before a result.
  final int? homeGoals;

  /// The recorded away goals, or null before a result.
  final int? awayGoals;

  /// The reader's own pick, or null when he made none.
  final H2hFixturePick? mine;

  /// The picks of the other players asked for, by player: only those who made
  /// one, and only once the fixture has kicked off.
  final Map<UserId, H2hFixturePick> others;
}
