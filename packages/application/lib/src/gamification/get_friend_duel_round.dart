import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/get_friend_duel.dart';
import 'package:application/src/gamification/get_my_h2h_round.dart';
import 'package:application/src/gamification/ports/friend_duel_pick_reader.dart';
import 'package:application/src/gamification/ports/h2h_round_fixture_reader.dart';
import 'package:application/src/gamification/ports/weekly_league_profile_reader.dart';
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

// NKtmd09d6b
/// One fixture of a round of a team room, with the player's pick and, once
/// the fixture has kicked off, the picks of his teammates and opponents.
final class FriendDuelTeamRoundFixture {
  /// Creates a fixture line.
  const FriendDuelTeamRoundFixture({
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
    required this.picks,
    required this.picksHidden,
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

  /// Where the fixture stands, as [FriendDuelRoundFixture.state].
  final H2hFixtureState state;

  /// The recorded home goals, or null before a result.
  final int? homeGoals;

  /// The recorded away goals, or null before a result.
  final int? awayGoals;

  /// The player's own pick, or null when he made none.
  final H2hFixturePick? mine;

  /// The picks of the teammates and opponents who made one, by player; empty
  /// until the fixture has kicked off.
  final Map<UserId, H2hFixturePick> picks;

  /// True while the others' picks are withheld: the fixture has not kicked
  /// off.
  final bool picksHidden;
}

/// A round of a team room as one of its players sees it, fixture by fixture.
final class FriendDuelTeamRoundPicks {
  /// Creates the picks of a round.
  const FriendDuelTeamRoundPicks({
    required this.groupId,
    required this.round,
    required this.status,
    required this.teamId,
    required this.opponentTeamId,
    required this.opponentHidden,
    required this.teammates,
    required this.opponents,
    required this.teams,
    required this.profiles,
    required this.fixtures,
  });

  /// The group the room belongs to.
  final GroupId groupId;

  /// The round's number inside the room; the final's is the number of teams.
  final int round;

  /// Where the round stands.
  final FriendDuelRoundStatus status;

  /// The player's team.
  final FriendDuelTeamId teamId;

  /// The team faced; null while it is secret ([opponentHidden]) and when the
  /// team has none.
  final FriendDuelTeamId? opponentTeamId;

  /// True while the opponent team is secret.
  final bool opponentHidden;

  /// The player's teammates, without him.
  final List<UserId> teammates;

  /// The players of the opposing team; empty while it is not named.
  final List<UserId> opponents;

  /// The room's teams, for their names.
  final List<FriendDuelTeam> teams;

  /// The name and picture version of each player of the room.
  final Map<UserId, WeeklyLeagueMemberProfile> profiles;

  /// The round's fixtures, by kickoff.
  final List<FriendDuelTeamRoundFixture> fixtures;
}

// NKtmd09d6c
/// A round of a room of either mode, as [GetFriendDuelRound.callAny] returns
/// it: an individual room's [FriendDuelRoundPicks] or a team room's
/// [FriendDuelTeamRoundPicks].
sealed class FriendDuelAnyRound {
  /// Creates a round of either mode.
  const FriendDuelAnyRound();
}

/// A round of an individual room.
final class FriendDuelSoloRound extends FriendDuelAnyRound {
  /// Wraps the round's [picks].
  const FriendDuelSoloRound(this.picks);

  /// The round, as [GetFriendDuelRound.call] reads it.
  final FriendDuelRoundPicks picks;
}

/// A round of a team room.
final class FriendDuelTeamsRound extends FriendDuelAnyRound {
  /// Wraps the round's [picks].
  const FriendDuelTeamsRound(this.picks);

  /// The round, as [GetFriendDuelRound.callTeam] reads it.
  final FriendDuelTeamRoundPicks picks;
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
/// **A team room is read by [callTeam]** (the plan's section 83): the player
/// sees his own pick, and for each fixture already kicked off the picks of his
/// teammates and of the opposing team. The opposing team is read from
/// [GetFriendDuel]'s team rounds and team final, so no player of it is asked
/// for while it is secret. A round's number runs `1 .. teams`, and [call]
/// stays the individual room's. In a knockout room
/// ([FriendDuelReading.knockout]) the rounds are the legs of his team's ties
/// instead, with no upper bound here.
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

  static const AppError _notTeamRoom = AppError.invariant(
    'friend_duel.not_team_room',
    'The room is not a team room',
  );

  /// Reads round [round] of the room [duelId] for [principal].
  Future<Result<FriendDuelRoundPicks>> call({
    required AuthenticatedUser principal,
    required String duelId,
    required int round,
  }) async {
    final read = await _readRoom(principal, duelId);
    if (read is Err<FriendDuelReading>) {
      return Result.err(read.error);
    }
    return _individual(principal, (read as Ok<FriendDuelReading>).value, round);
  }

  // NKtmd09d6c
  /// Reads round [round] of the room [duelId] for [principal], whatever the
  /// room's mode: an individual room by [call]'s rules, a team room by
  /// [callTeam]'s. The room is read once and its mode picks the branch, so a
  /// route that does not know the mode costs no second read.
  Future<Result<FriendDuelAnyRound>> callAny({
    required AuthenticatedUser principal,
    required String duelId,
    required int round,
  }) async {
    final read = await _readRoom(principal, duelId);
    if (read is Err<FriendDuelReading>) {
      return Result.err(read.error);
    }
    final reading = (read as Ok<FriendDuelReading>).value;
    if (reading.duel.mode == FriendDuelMode.teams) {
      final team = await _team(principal, reading, round);
      if (team is Err<FriendDuelTeamRoundPicks>) {
        return Result.err(team.error);
      }
      return Result.ok(
        FriendDuelTeamsRound((team as Ok<FriendDuelTeamRoundPicks>).value),
      );
    }
    final solo = await _individual(principal, reading, round);
    if (solo is Err<FriendDuelRoundPicks>) {
      return Result.err(solo.error);
    }
    return Result.ok(
      FriendDuelSoloRound((solo as Ok<FriendDuelRoundPicks>).value),
    );
  }

  Future<Result<FriendDuelReading>> _readRoom(
    AuthenticatedUser principal,
    String duelId,
  ) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final read = await _room.call(principal: principal, duelId: duelId);
    if (read is Err<FriendDuelReading>) {
      return Result.err(read.error);
    }
    return Result.ok((read as Ok<FriendDuelReading>).value);
  }

  Future<Result<FriendDuelRoundPicks>> _individual(
    AuthenticatedUser principal,
    FriendDuelReading reading,
    int round,
  ) async {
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
      final started = _hasStarted(fixture.kickoffAt, now);
      final revealed = !hidden && opponent != null && started;
      final state = _stateOf(
        counted: fixture.counted,
        homeGoals: fixture.homeGoals,
        awayGoals: fixture.awayGoals,
        started: started,
      );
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

  /// Reads round [round] of the TEAM room [duelId] for [principal].
  Future<Result<FriendDuelTeamRoundPicks>> callTeam({
    required AuthenticatedUser principal,
    required String duelId,
    required int round,
  }) async {
    final read = await _readRoom(principal, duelId);
    if (read is Err<FriendDuelReading>) {
      return Result.err(read.error);
    }
    return _team(principal, (read as Ok<FriendDuelReading>).value, round);
  }

  Future<Result<FriendDuelTeamRoundPicks>> _team(
    AuthenticatedUser principal,
    FriendDuelReading reading,
    int round,
  ) async {
    final duel = reading.duel;
    if (duel.mode != FriendDuelMode.teams) {
      return const Result.err(_notTeamRoom);
    }
    final reader = principal.userId;
    final mine = reading.playerTeams[reader];
    if (!reading.isMember || mine == null) {
      return const Result.err(_notAPlayer);
    }
    final count = duel.teamCount ?? 0;
    // NKtlg11b2
    if (round < 1 || (!reading.knockout && round > count)) {
      return const Result.err(_roundInvalid);
    }

    FriendDuelTeamId? opponent;
    var hidden = false;
    final FriendDuelRoundStatus status;
    if (!reading.knockout && round == count) {
      final decider = reading.teamFinal;
      final finalStatus = decider?.status;
      if (decider == null || finalStatus == null) {
        return const Result.err(_roundNotFound);
      }
      if (mine != decider.first && mine != decider.second) {
        return const Result.err(_notYourRound);
      }
      opponent = mine == decider.first ? decider.second : decider.first;
      status = finalStatus;
    } else {
      FriendDuelTeamRoundView? view;
      for (final candidate in reading.teamRounds) {
        if (candidate.round == round) {
          view = candidate;
        }
      }
      if (view == null) {
        return const Result.err(_roundNotFound);
      }
      opponent = view.opponentId ?? view.match?.opponentId;
      hidden = view.opponentHidden;
      status = view.status;
    }

    List<UserId> playersOf(FriendDuelTeamId team) => <UserId>[
      for (final player in reading.members)
        if (player != reader && reading.playerTeams[player] == team) player,
    ];
    final teammates = playersOf(mine);
    final opponents = opponent == null ? <UserId>[] : playersOf(opponent);
    final others = <UserId>[...teammates, ...opponents];

    final now = _clock.nowUtc().toUtc();
    final fixturesResult = await _picks.teamFixturesOf(
      duel: duel,
      round: round,
      reader: reader,
      others: others,
      nowUtc: now,
    );
    if (fixturesResult is Err<List<FriendDuelTeamFixture>>) {
      return Result.err(fixturesResult.error);
    }
    final fixtures = (fixturesResult as Ok<List<FriendDuelTeamFixture>>).value;

    final lines = <FriendDuelTeamRoundFixture>[];
    for (final fixture in fixtures) {
      final started = _hasStarted(fixture.kickoffAt, now);
      lines.add(
        FriendDuelTeamRoundFixture(
          fixtureId: fixture.fixtureId,
          homeTeam: fixture.homeTeam,
          awayTeam: fixture.awayTeam,
          homeTeamId: fixture.homeTeamId,
          awayTeamId: fixture.awayTeamId,
          kickoffAt: fixture.kickoffAt,
          counted: fixture.counted,
          state: _stateOf(
            counted: fixture.counted,
            homeGoals: fixture.homeGoals,
            awayGoals: fixture.awayGoals,
            started: started,
          ),
          homeGoals: fixture.homeGoals,
          awayGoals: fixture.awayGoals,
          mine: fixture.mine,
          // Checked here again: only a player asked for, only after kickoff.
          picks:
              Map<UserId, H2hFixturePick>.unmodifiable(<UserId, H2hFixturePick>{
                if (started)
                  for (final player in others) player: ?fixture.others[player],
              }),
          picksHidden: !started,
        ),
      );
    }

    return Result.ok(
      FriendDuelTeamRoundPicks(
        groupId: duel.groupId,
        round: round,
        status: status,
        teamId: mine,
        opponentTeamId: opponent,
        opponentHidden: hidden,
        teammates: List<UserId>.unmodifiable(teammates),
        opponents: List<UserId>.unmodifiable(opponents),
        teams: reading.teams,
        profiles: reading.profiles,
        fixtures: List<FriendDuelTeamRoundFixture>.unmodifiable(lines),
      ),
    );
  }

  static bool _hasStarted(DateTime? kickoffAt, DateTime now) =>
      GetMyH2hRound.hasKickedOff(kickoffAt: kickoffAt?.toUtc(), nowUtc: now);

  static H2hFixtureState _stateOf({
    required bool counted,
    required int? homeGoals,
    required int? awayGoals,
    required bool started,
  }) {
    if (!counted) {
      return H2hFixtureState.voided;
    }
    if (homeGoals != null && awayGoals != null) {
      return H2hFixtureState.finished;
    }
    return started ? H2hFixtureState.live : H2hFixtureState.notStarted;
  }
}
