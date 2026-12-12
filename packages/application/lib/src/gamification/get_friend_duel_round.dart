import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/get_friend_duel.dart';
import 'package:application/src/gamification/get_my_h2h_round.dart';
import 'package:application/src/gamification/ports/friend_duel_pick_reader.dart';
import 'package:application/src/gamification/ports/h2h_round_fixture_reader.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One fixture of a round of a friend duel room, with the player's pick and,
/// once the fixture has kicked off, the opponent's.
final class FriendDuelRoundFixture {
  /// Creates a fixture line.
  const FriendDuelRoundFixture({
    required this.fixtureId,
    required this.homeTeam,
    required this.awayTeam,
    required this.homeTeamId,
    required this.awayTeamId,
    required this.kickoffAt,
    required this.counted,
    required this.state,
    required this.homeGoals,
    required this.awayGoals,
    required this.mine,
    required this.theirs,
    required this.theirsHidden,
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

  /// Where the fixture stands, worked out as the public league's rounds do
  /// ([GetMyH2hRound]): void when it no longer counts, finished once a
  /// result is recorded, live once it has kicked off, else not started.
  final H2hFixtureState state;

  /// The recorded home goals, or null before a result.
  final int? homeGoals;

  /// The recorded away goals, or null before a result.
  final int? awayGoals;

  /// The player's own pick, or null when he made none.
  final H2hFixturePick? mine;

  /// The opponent's pick: only after kickoff, and null when they made none.
  final H2hFixturePick? theirs;

  /// True while the opponent's pick is withheld: the fixture has not kicked
  /// off, or the opponent is still secret. False when there is no opponent
  /// to hide.
  final bool theirsHidden;
}

/// A round of a friend duel room as its player sees it, fixture by fixture.
final class FriendDuelRoundPicks {
  /// Creates the picks of a round.
  const FriendDuelRoundPicks({
    required this.groupId,
    required this.round,
    required this.status,
    required this.opponentId,
    required this.opponentHidden,
    required this.fixtures,
  });

  /// The group the room belongs to.
  final GroupId groupId;

  /// The round's number inside the room; the final's is the room's size.
  final int round;

  /// Where the round stands.
  final FriendDuelRoundStatus status;

  /// The player's opponent in it; null while the opponent is secret
  /// ([opponentHidden]) and when the player has none (a bye).
  final UserId? opponentId;

  /// True while the opponent is secret (the plan's section 1).
  final bool opponentHidden;

  /// The round's fixtures, by kickoff.
  final List<FriendDuelRoundFixture> fixtures;
}

/// Use-case: reads the fixtures of one round of a friend duel room with the
/// picks on them (docs/handoff/friends-duels-plan.md, fdl26b).
///
/// **A player reads only the rounds he plays** (owner, 2026-12-13): the
/// rounds of the round-robin, where he has an opponent or a bye, and the
/// final only when he is one of its two finalists. Anybody else -- a member
/// of the group who holds no seat included -- is refused
/// `friend_duel.not_a_player`, and a final he does not play
/// `friend_duel.not_your_round`.
///
/// **The room, the round and the opponent are [GetFriendDuel]'s**: the
/// round and its opponent are read from what that use-case already decided,
/// so the secrecy of the opponent (until the round's first kickoff) has one
/// source. While the opponent is secret no pick of anybody but the player's
/// is read.
///
/// **The opponent's pick stays secret until its fixture kicks off.** A pick
/// of theirs leaves this use-case only for a fixture with a registered
/// kickoff that `FixtureLock` finds locked against the server [Clock] -- the
/// adapter withholds it first, and this use-case checks it again, so a
/// careless adapter cannot leak it. The device clock plays no part.
///
/// Refusals, in order: a room that is missing, deleted or not the reader's to
/// see, `friend_duel.not_found`; a round outside `1 .. size`,
/// `friend_duel.round_invalid`; a round the room does not have yet,
/// `friend_duel.round_not_found`.
///
/// Never throws; returns a typed [Result].
final class GetFriendDuelRound {
  /// Creates the use-case over its collaborators.
  const GetFriendDuelRound({
    required GetFriendDuel room,
    required FriendDuelPickReader picks,
    required Clock clock,
  }) : _room = room,
       _picks = picks,
       _clock = clock;

  final GetFriendDuel _room;
  final FriendDuelPickReader _picks;
  final Clock _clock;

  static const AppError _notAPlayer = AppError.authorization(
    'friend_duel.not_a_player',
    'Only a player of the room reads the picks of its rounds',
  );

  static const AppError _notYourRound = AppError.authorization(
    'friend_duel.not_your_round',
    'Only the two finalists read the picks of the final',
  );

  static const AppError _roundInvalid = AppError.validation(
    'friend_duel.round_invalid',
    'The round is not a round of this room',
  );

  static const AppError _roundNotFound = AppError.invariant(
    'friend_duel.round_not_found',
    'The room has no such round yet',
  );

  /// Reads round [round] of the room [duelId] for [principal].
  Future<Result<FriendDuelRoundPicks>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required int round,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final read = await _room.call(principal: principal, duelId: duelId);
    if (read is Err<FriendDuelReading>) {
      return Result.err(read.error);
    }
    final reading = (read as Ok<FriendDuelReading>).value;
    if (!reading.isMember) {
      return const Result.err(_notAPlayer);
    }
    final duel = reading.duel;
    if (round < 1 || round > duel.size) {
      return const Result.err(_roundInvalid);
    }
    final reader = principal.userId;

    UserId? opponent;
    var hidden = false;
    final FriendDuelRoundStatus status;
    if (round == duel.size) {
      final decider = reading.finalMatch;
      final finalStatus = decider?.status;
      if (decider == null || finalStatus == null) {
        return const Result.err(_roundNotFound);
      }
      if (reader != decider.first && reader != decider.second) {
        return const Result.err(_notYourRound);
      }
      opponent = reader == decider.first ? decider.second : decider.first;
      status = finalStatus;
    } else {
      FriendDuelRoundView? view;
      for (final candidate in reading.rounds) {
        if (candidate.round == round) {
          view = candidate;
        }
      }
      if (view == null) {
        return const Result.err(_roundNotFound);
      }
      opponent = view.opponentId;
      hidden = view.opponentHidden;
      status = view.status;
    }

    final now = _clock.nowUtc().toUtc();
    final fixturesResult = await _picks.fixturesOf(
      duel: duel,
      round: round,
      reader: reader,
      opponent: hidden ? null : opponent,
      nowUtc: now,
    );
    if (fixturesResult is Err<List<H2hRoundFixture>>) {
      return Result.err(fixturesResult.error);
    }
    final fixtures = (fixturesResult as Ok<List<H2hRoundFixture>>).value;

    final lines = <FriendDuelRoundFixture>[];
    for (final fixture in fixtures) {
      final started = GetMyH2hRound.hasKickedOff(
        kickoffAt: fixture.kickoffAt?.toUtc(),
        nowUtc: now,
      );
      final revealed = !hidden && opponent != null && started;
      final H2hFixtureState state;
      if (!fixture.counted) {
        state = H2hFixtureState.voided;
      } else if (fixture.homeGoals != null && fixture.awayGoals != null) {
        state = H2hFixtureState.finished;
      } else if (started) {
        state = H2hFixtureState.live;
      } else {
        state = H2hFixtureState.notStarted;
      }
      lines.add(
        FriendDuelRoundFixture(
          fixtureId: fixture.fixtureId,
          homeTeam: fixture.homeTeam,
          awayTeam: fixture.awayTeam,
          homeTeamId: fixture.homeTeamId,
          awayTeamId: fixture.awayTeamId,
          kickoffAt: fixture.kickoffAt,
          counted: fixture.counted,
          state: state,
          homeGoals: fixture.homeGoals,
          awayGoals: fixture.awayGoals,
          mine: fixture.mine,
          theirs: revealed ? fixture.theirs : null,
          theirsHidden: hidden || (opponent != null && !started),
        ),
      );
    }

    return Result.ok(
      FriendDuelRoundPicks(
        groupId: duel.groupId,
        round: round,
        status: status,
        opponentId: opponent,
        opponentHidden: hidden,
        fixtures: List<FriendDuelRoundFixture>.unmodifiable(lines),
      ),
    );
  }
}
