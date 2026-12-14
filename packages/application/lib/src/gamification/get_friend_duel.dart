import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/friend_duel_sheet_reader.dart';
import 'package:application/src/gamification/ports/friend_duel_store.dart';
import 'package:application/src/gamification/ports/friend_duel_team_store.dart';
import 'package:application/src/gamification/ports/friend_duel_tie_store.dart';
import 'package:application/src/gamification/ports/weekly_league_profile_reader.dart';
import 'package:application/src/group/ports/group_repository.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Where a round of a friend duel room stands.
enum FriendDuelRoundStatus {
  /// Its fixture list is not frozen yet.
  upcoming,

  /// Started, not every result is in.
  live,

  /// Every result is in.
  settled,
}

/// Whether the opponent of a round in [status] is still secret at [now]
/// (the plan's section 1): until the round's first fixture that counts
/// ([firstKickoff]) has kicked off, by the rule that closes predictions
/// (`FixtureLock`: at or after the kickoff). A round not started is secret,
/// a settled one is not, and a live one with no kickoff known stays secret.
bool friendDuelOpponentSecret({
  required FriendDuelRoundStatus status,
  required DateTime? firstKickoff,
  required DateTime now,
}) {
  switch (status) {
    case FriendDuelRoundStatus.upcoming:
      return true;
    case FriendDuelRoundStatus.settled:
      return false;
    case FriendDuelRoundStatus.live:
      return firstKickoff == null || now.toUtc().isBefore(firstKickoff.toUtc());
  }
}

/// One round of the room as a player sees it.
final class FriendDuelRoundView {
  /// Creates a round view.
  const FriendDuelRoundView({
    required this.round,
    required this.day,
    required this.status,
    required this.fixtureCount,
    this.firstKickoff,
    required this.opponentId,
    required this.match,
    this.opponentHidden = false,
    this.revealsAt,
    this.ownPoints,
  });

  /// 1-based number of the round inside the room.
  final int round;

  /// The Riyadh day of the public round it is played on, as a UTC midnight.
  final DateTime day;

  /// Where it stands.
  final FriendDuelRoundStatus status;

  /// How many fixtures count in it.
  final int fixtureCount;

  /// When its first fixture that counts kicks off (UTC); null until its
  /// fixture list is frozen.
  final DateTime? firstKickoff;

  /// The player's opponent in it; null while the opponent is secret
  /// ([opponentHidden]).
  final UserId? opponentId;

  /// The player's match so far: null while the round is not started and
  /// while the opponent is secret.
  final H2hMatch? match;

  /// True while the opponent is secret: [opponentId] and [match] are then
  /// null.
  final bool opponentHidden;

  /// When the secret opponent is named: the round's first kickoff. Null when
  /// the round is not started or no kickoff is known.
  final DateTime? revealsAt;

  /// The player's own stored points in a started round whose opponent is
  /// still secret; null otherwise ([match] carries them).
  final int? ownPoints;
}

/// The final of a room whose rounds are all in.
final class FriendDuelFinalView {
  /// Creates a final view.
  const FriendDuelFinalView({
    required this.round,
    required this.first,
    required this.second,
    required this.status,
    this.decision,
  });

  /// The final's number inside the room: the room's size.
  final int round;

  /// The first of the room's table.
  final UserId first;

  /// The second of the room's table.
  final UserId second;

  /// Where the final's round stands; null while the league has not approved
  /// a public round for it.
  final FriendDuelRoundStatus? status;

  /// Who won it and by which rule; null until the final's round is settled.
  final FriendDuelFinalDecision? decision;
}

// NKtmd09d3
/// One round of a team room as one of its players sees it.
final class FriendDuelTeamRoundView {
  /// Creates a round view.
  const FriendDuelTeamRoundView({
    required this.round,
    required this.day,
    required this.status,
    required this.fixtureCount,
    this.firstKickoff,
    required this.match,
    this.opponentId,
    this.opponentHidden = false,
    this.revealsAt,
    this.ownPoints,
  });

  /// 1-based number of the round inside the room.
  final int round;

  /// The Riyadh day of the public round it is played on, as a UTC midnight.
  final DateTime day;

  /// Where it stands.
  final FriendDuelRoundStatus status;

  /// How many fixtures count in it.
  final int fixtureCount;

  /// When its first fixture that counts kicks off (UTC); null until its
  /// fixture list is frozen.
  final DateTime? firstKickoff;

  /// The team's match so far; null while the round is not started and while
  /// the opponent is secret.
  final FriendDuelTeamMatch? match;

  /// The opposing team of a knockout leg, known from the draw before the
  /// match starts; null in a round-robin room ([match] carries it there).
  final FriendDuelTeamId? opponentId;

  /// True while the opponent team is secret: [match] is then null.
  final bool opponentHidden;

  /// When the secret opponent is named: the round's first kickoff. Null when
  /// the round is not started or no kickoff is known.
  final DateTime? revealsAt;

  /// The team's own points in a started round whose opponent is still
  /// secret; null otherwise ([match] carries them).
  final int? ownPoints;
}

/// The final of a team room whose rounds are all in.
final class FriendDuelTeamFinalView {
  /// Creates a final view.
  const FriendDuelTeamFinalView({
    required this.round,
    required this.first,
    required this.second,
    required this.status,
    this.decision,
    this.winner,
  });

  /// The final's number inside the room: the number of teams.
  final int round;

  /// The first of the room's table.
  final FriendDuelTeamId first;

  /// The second of the room's table.
  final FriendDuelTeamId second;

  /// Where the final's round stands; null while the league has not approved
  /// a public round for it.
  final FriendDuelRoundStatus? status;

  /// Who won it and by which rule; null until the final's round is settled.
  final FriendDuelTeamFinalDecision? decision;

  /// Who won a knockout final; null until its tie is decided, and in a
  /// round-robin room ([decision] carries it there).
  final FriendDuelTeamId? winner;
}

/// A friend duel room as one reader sees it.
final class FriendDuelReading {
  /// Creates a reading.
  const FriendDuelReading({
    required this.duel,
    required this.readerId,
    required this.members,
    required this.isMember,
    this.placings = const <H2hPlacing>[],
    this.profiles = const <UserId, WeeklyLeagueMemberProfile>{},
    this.rounds = const <FriendDuelRoundView>[],
    this.finalMatch,
    this.championId,
    this.teams = const <FriendDuelTeam>[],
    this.playerTeams = const <UserId, FriendDuelTeamId>{},
    this.teamPlacings = const <FriendDuelTeamStanding>[],
    this.teamRounds = const <FriendDuelTeamRoundView>[],
    this.teamFinal,
    this.championTeamId,
    this.knockout = false,
  });

  /// The room as stored.
  final FriendDuel duel;

  /// The user this reading was made for.
  final UserId readerId;

  /// The players seated, the creator first.
  final List<UserId> members;

  /// Whether the reader holds a seat in the room.
  final bool isMember;

  /// The room's table over its settled rounds, best first; empty until the
  /// room is approved.
  final List<H2hPlacing> placings;

  /// The name and picture version of each player, keyed by user.
  final Map<UserId, WeeklyLeagueMemberProfile> profiles;

  /// Every round of the room that exists so far, oldest first. Only for a
  /// player of the room: any other reader of it gets none.
  final List<FriendDuelRoundView> rounds;

  /// The final, once every round of the room is settled.
  final FriendDuelFinalView? finalMatch;

  /// The champion the server stored when it finished the room; null for a
  /// room that is not finished. The lists name the same one.
  final UserId? championId;

  // NKtmd09d1
  /// The teams of a team room, oldest first; empty for an individual room.
  final List<FriendDuelTeam> teams;

  /// The team of each seated player of a team room; empty for an individual
  /// room.
  final Map<UserId, FriendDuelTeamId> playerTeams;

  /// The table of an approved team room over its settled rounds, best first
  /// ([placings] stays empty there).
  final List<FriendDuelTeamStanding> teamPlacings;

  /// Every round of an approved team room that exists so far, oldest first
  /// ([rounds] stays empty there). Only for a player of the room.
  final List<FriendDuelTeamRoundView> teamRounds;

  /// The final of a team room, once every round is settled ([finalMatch]
  /// stays null there).
  final FriendDuelTeamFinalView? teamFinal;

  /// The champion team the server stored when it finished a team room; null
  /// otherwise ([championId] stays null there).
  final FriendDuelTeamId? championTeamId;

  /// Whether this team room was read from its knockout ties.
  final bool knockout;
}

/// Use-case: reads one friend duel room (docs/handoff/friends-duels-plan.md,
/// fdl10).
///
/// **Who sees what** (the plan's section 1): the players of the room see its
/// rounds; every member of the group sees its table. A player who left the
/// group keeps his seat, so he still reads the room. Anybody else, and a
/// room that is missing or deleted, is `friend_duel.not_found` (the
/// choice of fdl07, section 14 of the plan: nobody learns of a room that is
/// not theirs). A suspended room is read as it stands and says so
/// ([FriendDuel.isSuspended]).
///
/// **It ranks; it does not score.** The table is `H2hLeaguePolicy.table` and
/// `order` over the SETTLED rounds, the rules of the head-to-head league; a
/// live round shows as the player's own match, never in the table. The room
/// is read until it is approved from its store alone (the players, no
/// rounds); the sheet is read only for an approved room.
///
/// **The opponent is secret until the round's first kickoff**
/// ([friendDuelOpponentSecret]): a round not started, or live before its
/// first fixture kicks off, carries no opponent and no match, only the
/// player's own points.
///
/// **The final** appears once every round of the room is settled: the first
/// of the table against the second. It is decided
/// (`FriendDuelFinal.decide`) once the final's round is settled. The room's
/// status is not read for this: moving the room to `final` and `finished` is
/// not a step of this use-case.
///
/// **The champion** of a finished room is the one the server stored when it
/// finished the room ([FriendDuelStore.championOf]), the same the lists name.
/// It is not recomputed: a result corrected after the crowning changes the
/// decision of the final, never the champion.
///
/// **An approved team room** (section 16 of the plan) is read by the same
/// rules between TEAMS: [FriendDuelReading.teamPlacings], `teamRounds`,
/// `teamFinal` and `championTeamId`; the individual fields stay empty. A
/// round's figures are the stored points of each team's players, added up
/// (`FriendDuelTeamScoring`).
///
/// Never throws; returns a typed [Result].
final class GetFriendDuel {
  /// Creates the use-case over its collaborators.
  const GetFriendDuel({
    required FriendDuelStore store,
    required FriendDuelSheetReader sheets,
    required GroupRepository groups,
    required WeeklyLeagueProfileReader profiles,
    required Clock clock,
    FriendDuelTeamStore? teams,
    FriendDuelTieStore? ties,
  }) : _store = store,
       _teams = teams,
       _ties = ties,
       _sheets = sheets,
       _groups = groups,
       _profiles = profiles,
       _clock = clock;

  final FriendDuelStore _store;
  final FriendDuelTeamStore? _teams;
  final FriendDuelTieStore? _ties;
  final FriendDuelSheetReader _sheets;
  final GroupRepository _groups;
  final WeeklyLeagueProfileReader _profiles;
  final Clock _clock;

  static const AppError _notFound = AppError.invariant(
    'friend_duel.not_found',
    'There is no such room',
  );

  static const AppError _inconsistent = AppError.invariant(
    'friend_duel.sheet_inconsistent',
    'The seats of the room are not a complete draw',
  );

  static const AppError _teamsUnavailable = AppError.invariant(
    'friend_duel.teams_unavailable',
    'Team rooms cannot be read yet',
  );

  /// Reads the room [duelId] for [principal].
  Future<Result<FriendDuelReading>> call({
    required AuthenticatedUser principal,
    required String duelId,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final idResult = FriendDuelId.tryParse(duelId);
    if (idResult is Err<FriendDuelId>) {
      return Result.err(idResult.error);
    }
    final id = (idResult as Ok<FriendDuelId>).value;

    final found = await _store.findById(id);
    if (found is Err<FriendDuel?>) {
      return Result.err(found.error);
    }
    final duel = (found as Ok<FriendDuel?>).value;
    if (duel == null || duel.isDeleted) {
      return const Result.err(_notFound);
    }
    final reader = principal.userId;

    // A member of the group reads the room; so does a player who left it.
    List<UserId>? seated;
    final membership = await _groups.findMembership(duel.groupId, reader);
    if (membership is Err<GroupMembership?>) {
      return Result.err(membership.error);
    }
    if ((membership as Ok<GroupMembership?>).value == null) {
      final players = await _store.playersOf(id);
      if (players is Err<List<UserId>>) {
        return Result.err(players.error);
      }
      seated = (players as Ok<List<UserId>>).value;
      if (!seated.contains(reader)) {
        return const Result.err(_notFound);
      }
    }

    if (!duel.status.isApproved) {
      if (seated == null) {
        final players = await _store.playersOf(id);
        if (players is Err<List<UserId>>) {
          return Result.err(players.error);
        }
        seated = (players as Ok<List<UserId>>).value;
      }
      var teams = const <FriendDuelTeam>[];
      var playerTeams = const <UserId, FriendDuelTeamId>{};
      if (duel.mode == FriendDuelMode.teams) {
        final read = await _teamSeatsOf(id);
        if (read is Err<_TeamSeats>) {
          return Result.err(read.error);
        }
        (:teams, :playerTeams) = (read as Ok<_TeamSeats>).value;
      }
      final profiles = await _profiles.profilesOf(seated);
      if (profiles is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
        return Result.err(profiles.error);
      }
      return Result.ok(
        FriendDuelReading(
          duel: duel,
          readerId: reader,
          members: List<UserId>.unmodifiable(seated),
          isMember: seated.contains(reader),
          profiles:
              (profiles as Ok<Map<UserId, WeeklyLeagueMemberProfile>>).value,
          teams: teams,
          playerTeams: playerTeams,
        ),
      );
    }

    final sheetResult = await _sheets.sheetOf(duel);
    if (sheetResult is Err<FriendDuelSheet>) {
      return Result.err(sheetResult.error);
    }
    final sheet = (sheetResult as Ok<FriendDuelSheet>).value;
    if (duel.mode == FriendDuelMode.teams) {
      return _readTeamRoom(duel, sheet, reader, seated);
    }
    if (!isCompleteFriendDuelDraw(sheet, duel.size)) {
      return const Result.err(_inconsistent);
    }

    final ordered = [...sheet.members]
      ..sort((a, b) {
        final byTime = a.joinedAt.compareTo(b.joinedAt);
        return byTime != 0 ? byTime : a.slot.compareTo(b.slot);
      });
    final members = <UserId>[for (final member in ordered) member.userId];
    final isMember = members.contains(reader);

    FriendDuelRoundStatus statusOf(int number) => _roundStatus(sheet, number);

    // The round-robin's rounds are 1 .. size - 1, oldest first; the final's
    // is `size` and never enters the table.
    final robin = <H2hRoundRef>[
      for (final round in sheet.rounds)
        if (round.number >= 1 && round.number < duel.size) round,
    ]..sort((a, b) => a.number.compareTo(b.number));
    final started = <H2hRoundRef>[
      for (final round in robin)
        if (statusOf(round.number) != FriendDuelRoundStatus.upcoming) round,
    ];
    final table = friendDuelTable(sheet: sheet, size: duel.size);
    final placings = table.placings;

    // The player's matches over every started round, live ones included.
    final views = <FriendDuelRoundView>[];
    if (isMember) {
      final myMatches = <int, H2hMatch>{};
      for (final standing in H2hLeaguePolicy.table(
        capacity: duel.size,
        members: sheet.members,
        rounds: started,
        scores: sheet.scores,
        turns: sheet.turns,
      )) {
        if (standing.userId == reader) {
          for (final match in standing.matches) {
            myMatches[match.round] = match;
          }
        }
      }
      final now = _clock.nowUtc().toUtc();
      for (final round in robin) {
        final status = statusOf(round.number);
        final firstKickoff = sheet.firstKickoffs[round.number];
        final fixtureCount = sheet.fixtureCounts[round.number] ?? 0;
        final match = myMatches[round.number];
        if (friendDuelOpponentSecret(
          status: status,
          firstKickoff: firstKickoff,
          now: now,
        )) {
          views.add(
            FriendDuelRoundView(
              round: round.number,
              day: round.day,
              status: status,
              fixtureCount: fixtureCount,
              firstKickoff: firstKickoff,
              opponentId: null,
              match: null,
              opponentHidden: true,
              revealsAt: status == FriendDuelRoundStatus.live
                  ? firstKickoff
                  : null,
              ownPoints: match?.points,
            ),
          );
          continue;
        }
        views.add(
          FriendDuelRoundView(
            round: round.number,
            day: round.day,
            status: status,
            fixtureCount: fixtureCount,
            firstKickoff: firstKickoff,
            opponentId: match?.opponentId,
            match: match,
          ),
        );
      }
    }

    FriendDuelFinalView? finalView;
    if (table.complete && placings.length >= 2) {
      final first = placings[0].standing.userId;
      final second = placings[1].standing.userId;
      final finalRound = sheet.rounds.where((r) => r.number == duel.size);
      final finalStatus = finalRound.isEmpty ? null : statusOf(duel.size);
      FriendDuelFinalDecision? decision;
      if (finalStatus == FriendDuelRoundStatus.settled) {
        final decided = await decideFriendDuelFinal(
          sheets: _sheets,
          duel: duel,
          first: first,
          second: second,
        );
        if (decided is Err<FriendDuelFinalDecision>) {
          return Result.err(decided.error);
        }
        decision = (decided as Ok<FriendDuelFinalDecision>).value;
      }
      finalView = FriendDuelFinalView(
        round: duel.size,
        first: first,
        second: second,
        status: finalStatus,
        decision: decision,
      );
    }

    UserId? champion;
    if (duel.status == FriendDuelStatus.finished) {
      final stored = await _store.championOf(id);
      if (stored is Err<UserId?>) {
        return Result.err(stored.error);
      }
      champion = (stored as Ok<UserId?>).value;
    }

    final profiles = await _profiles.profilesOf(members);
    if (profiles is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return Result.err(profiles.error);
    }
    return Result.ok(
      FriendDuelReading(
        duel: duel,
        readerId: reader,
        members: List<UserId>.unmodifiable(members),
        isMember: isMember,
        placings: placings,
        profiles:
            (profiles as Ok<Map<UserId, WeeklyLeagueMemberProfile>>).value,
        rounds: views,
        finalMatch: finalView,
        championId: champion,
      ),
    );
  }

  /// The page of the approved team room [duel]; [seated] is its players when
  /// the access check already read them.
  Future<Result<FriendDuelReading>> _readTeamRoom(
    FriendDuel duel,
    FriendDuelSheet sheet,
    UserId reader,
    List<UserId>? seated,
  ) async {
    final read = await _teamSeatsOf(duel.id);
    if (read is Err<_TeamSeats>) {
      return Result.err(read.error);
    }
    final (:teams, :playerTeams) = (read as Ok<_TeamSeats>).value;
    final count = duel.teamCount ?? 0;
    if (teams.length != count || playerTeams.length != duel.size) {
      return const Result.err(_inconsistent);
    }
    var members = seated;
    if (members == null) {
      final players = await _store.playersOf(duel.id);
      if (players is Err<List<UserId>>) {
        return Result.err(players.error);
      }
      members = (players as Ok<List<UserId>>).value;
    }
    final tieStore = _ties;
    if (tieStore != null) {
      return _readKnockoutRoom(
        duel: duel,
        sheet: sheet,
        reader: reader,
        members: members,
        teams: teams,
        playerTeams: playerTeams,
        store: tieStore,
      );
    }
    final ranked = friendDuelTeamTable(
      sheet: sheet,
      teams: teams,
      playerTeams: playerTeams,
    );
    if (ranked is Err<FriendDuelTeamTable>) {
      return Result.err(ranked.error);
    }
    final (:placings, :complete) = (ranked as Ok<FriendDuelTeamTable>).value;

    final mine = playerTeams[reader];
    final views = <FriendDuelTeamRoundView>[];
    if (mine != null) {
      final robin = <H2hRoundRef>[
        for (final round in sheet.rounds)
          if (round.number >= 1 && round.number < count) round,
      ]..sort((a, b) => a.number.compareTo(b.number));
      // The team's matches over every started round, live ones included.
      final played = FriendDuelTeamScoring.table(
        teams: teams,
        rosters: playerTeams,
        settledRounds: <int>{
          for (final round in robin)
            if (_roundStatus(sheet, round.number) !=
                FriendDuelRoundStatus.upcoming)
              round.number,
        },
        scores: sheet.scores,
        turns: sheet.turns,
      );
      if (played is Err<List<FriendDuelTeamStanding>>) {
        return Result.err(played.error);
      }
      final matches = <int, FriendDuelTeamMatch>{
        for (final standing
            in (played as Ok<List<FriendDuelTeamStanding>>).value)
          if (standing.teamId == mine)
            for (final match in standing.matches) match.round: match,
      };
      final now = _clock.nowUtc().toUtc();
      for (final round in robin) {
        final status = _roundStatus(sheet, round.number);
        final firstKickoff = sheet.firstKickoffs[round.number];
        final match = matches[round.number];
        final secret = friendDuelOpponentSecret(
          status: status,
          firstKickoff: firstKickoff,
          now: now,
        );
        views.add(
          FriendDuelTeamRoundView(
            round: round.number,
            day: round.day,
            status: status,
            fixtureCount: sheet.fixtureCounts[round.number] ?? 0,
            firstKickoff: firstKickoff,
            match: secret ? null : match,
            opponentHidden: secret,
            revealsAt: secret && status == FriendDuelRoundStatus.live
                ? firstKickoff
                : null,
            ownPoints: secret ? match?.points : null,
          ),
        );
      }
    }

    FriendDuelTeamFinalView? finalView;
    if (complete && placings.length >= 2) {
      final finalRound = sheet.rounds.where((r) => r.number == count);
      final finalStatus = finalRound.isEmpty
          ? null
          : _roundStatus(sheet, count);
      FriendDuelTeamFinalDecision? decision;
      if (finalStatus == FriendDuelRoundStatus.settled) {
        final decided = await decideFriendDuelTeamFinal(
          sheets: _sheets,
          duel: duel,
          first: placings[0],
          second: placings[1],
          playerTeams: playerTeams,
        );
        if (decided is Err<FriendDuelTeamFinalDecision>) {
          return Result.err(decided.error);
        }
        decision = (decided as Ok<FriendDuelTeamFinalDecision>).value;
      }
      finalView = FriendDuelTeamFinalView(
        round: count,
        first: placings[0].teamId,
        second: placings[1].teamId,
        status: finalStatus,
        decision: decision,
      );
    }

    FriendDuelTeamId? champion;
    final teamStore = _teams;
    if (duel.status == FriendDuelStatus.finished && teamStore != null) {
      final stored = await teamStore.championTeamOf(duel.id);
      if (stored is Err<FriendDuelTeamId?>) {
        return Result.err(stored.error);
      }
      champion = (stored as Ok<FriendDuelTeamId?>).value;
    }

    final profiles = await _profiles.profilesOf(members);
    if (profiles is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return Result.err(profiles.error);
    }
    return Result.ok(
      FriendDuelReading(
        duel: duel,
        readerId: reader,
        members: List<UserId>.unmodifiable(members),
        isMember: mine != null,
        profiles:
            (profiles as Ok<Map<UserId, WeeklyLeagueMemberProfile>>).value,
        teams: teams,
        playerTeams: playerTeams,
        teamPlacings: placings,
        teamRounds: List<FriendDuelTeamRoundView>.unmodifiable(views),
        teamFinal: finalView,
        championTeamId: champion,
      ),
    );
  }

  // NKtlg11b1
  /// The page of the approved team room [duel] read from its knockout ties:
  /// no table; the reader's rounds are the legs of his team's ties, and the
  /// final is the tie of the last stage. The draw is public
  /// (`GetFriendDuelTies`), so no opponent is secret here.
  Future<Result<FriendDuelReading>> _readKnockoutRoom({
    required FriendDuel duel,
    required FriendDuelSheet sheet,
    required UserId reader,
    required List<UserId> members,
    required List<FriendDuelTeam> teams,
    required Map<UserId, FriendDuelTeamId> playerTeams,
    required FriendDuelTieStore store,
  }) async {
    final listed = await store.tiesOf(duel.id);
    if (listed is Err<List<FriendDuelTie>>) {
      return Result.err(listed.error);
    }
    final ties = (listed as Ok<List<FriendDuelTie>>).value;
    final totals = <(FriendDuelTeamId, int), int>{
      for (final score in FriendDuelTeamScoring.roundScores(
        rosters: playerTeams,
        scores: sheet.scores,
      ))
        (score.teamId, score.round): score.points,
    };
    final days = <int, DateTime>{
      for (final round in sheet.rounds) round.number: round.day,
    };
    final mine = playerTeams[reader];
    final stageCount = FriendDuelTiePolicy.stageCount(duel.teamCount ?? 0);

    final views = <FriendDuelTeamRoundView>[];
    FriendDuelTeamFinalView? finalView;
    for (final tie in ties) {
      final second = tie.secondTeamId;
      if (second == null) {
        continue;
      }
      if (tie.stage == stageCount && tie.legs.isNotEmpty) {
        final opening = tie.legs.first.roundNo;
        finalView = FriendDuelTeamFinalView(
          round: opening,
          first: tie.firstTeamId,
          second: second,
          status: !days.containsKey(opening)
              ? null
              : tie.winnerTeamId != null
              ? FriendDuelRoundStatus.settled
              : sheet.lockedRounds.contains(opening)
              ? FriendDuelRoundStatus.live
              : FriendDuelRoundStatus.upcoming,
          winner: tie.winnerTeamId,
        );
      }
      if (mine != tie.firstTeamId && mine != second) {
        continue;
      }
      final own = mine == second ? second : tie.firstTeamId;
      final other = mine == second ? tie.firstTeamId : second;
      for (final leg in tie.legs) {
        final number = leg.roundNo;
        final day = days[number];
        if (day == null) {
          continue;
        }
        final status = _roundStatus(sheet, number);
        final points = totals[(own, number)] ?? 0;
        final against = totals[(other, number)] ?? 0;
        views.add(
          FriendDuelTeamRoundView(
            round: number,
            day: day,
            status: status,
            fixtureCount: sheet.fixtureCounts[number] ?? 0,
            firstKickoff: sheet.firstKickoffs[number],
            opponentId: other,
            match: status == FriendDuelRoundStatus.upcoming
                ? null
                : FriendDuelTeamMatch(
                    round: number,
                    opponentId: other,
                    points: points,
                    opponentPoints: against,
                    result: points > against
                        ? H2hMatchResult.win
                        : points < against
                        ? H2hMatchResult.loss
                        : H2hMatchResult.draw,
                  ),
          ),
        );
      }
    }
    views.sort((a, b) => a.round.compareTo(b.round));

    FriendDuelTeamId? champion;
    final teamStore = _teams;
    if (duel.status == FriendDuelStatus.finished && teamStore != null) {
      final stored = await teamStore.championTeamOf(duel.id);
      if (stored is Err<FriendDuelTeamId?>) {
        return Result.err(stored.error);
      }
      champion = (stored as Ok<FriendDuelTeamId?>).value;
    }

    final profiles = await _profiles.profilesOf(members);
    if (profiles is Err<Map<UserId, WeeklyLeagueMemberProfile>>) {
      return Result.err(profiles.error);
    }
    return Result.ok(
      FriendDuelReading(
        duel: duel,
        readerId: reader,
        members: List<UserId>.unmodifiable(members),
        isMember: mine != null,
        profiles:
            (profiles as Ok<Map<UserId, WeeklyLeagueMemberProfile>>).value,
        teams: teams,
        playerTeams: playerTeams,
        teamRounds: List<FriendDuelTeamRoundView>.unmodifiable(views),
        teamFinal: finalView,
        championTeamId: champion,
        knockout: true,
      ),
    );
  }

  /// The teams of the team room [id] and the team of each of its players.
  Future<Result<_TeamSeats>> _teamSeatsOf(FriendDuelId id) async {
    final store = _teams;
    if (store == null) {
      return const Result.err(_teamsUnavailable);
    }
    final teams = await store.teamsOf(id);
    if (teams is Err<List<FriendDuelTeam>>) {
      return Result.err(teams.error);
    }
    final rosters = await store.rostersOf(id);
    if (rosters is Err<Map<FriendDuelTeamId, List<UserId>>>) {
      return Result.err(rosters.error);
    }
    final byTeam = (rosters as Ok<Map<FriendDuelTeamId, List<UserId>>>).value;
    return Result.ok((
      teams: List<FriendDuelTeam>.unmodifiable(
        (teams as Ok<List<FriendDuelTeam>>).value,
      ),
      playerTeams:
          Map<UserId, FriendDuelTeamId>.unmodifiable(<UserId, FriendDuelTeamId>{
            for (final MapEntry(key: team, value: players) in byTeam.entries)
              for (final player in players) player: team,
          }),
    ));
  }
}

/// What [GetFriendDuel] reads of a team room besides its players.
typedef _TeamSeats = ({
  List<FriendDuelTeam> teams,
  Map<UserId, FriendDuelTeamId> playerTeams,
});

/// The result the screen shows for [view], or null when it shows none: the
/// league's display rule (`h2hShownResultOf`). A live round compares the
/// stored points alone, so it tells nothing about what the opponent holds on
/// fixtures not kicked off yet.
H2hMatchResult? friendDuelShownResultOf(FriendDuelRoundView view) {
  final match = view.match;
  if (match == null) {
    return null;
  }
  switch (view.status) {
    case FriendDuelRoundStatus.upcoming:
      return null;
    case FriendDuelRoundStatus.settled:
      return match.result;
    case FriendDuelRoundStatus.live:
      if (!match.present) {
        return H2hMatchResult.loss;
      }
      final mine = match.points.toDouble();
      if (mine > match.opponentPoints) {
        return H2hMatchResult.win;
      }
      if (mine < match.opponentPoints) {
        return H2hMatchResult.loss;
      }
      return H2hMatchResult.draw;
  }
}

/// The room's table over its settled round-robin rounds (`1 .. size - 1`), and
/// whether all of them are settled. The final never enters the table. Shared by
/// [GetFriendDuel] and `AdvanceFriendDuels`, so both see the same finalists.
({List<H2hPlacing> placings, bool complete}) friendDuelTable({
  required FriendDuelSheet sheet,
  required int size,
}) {
  final robin = <H2hRoundRef>[
    for (final round in sheet.rounds)
      if (round.number >= 1 && round.number < size) round,
  ]..sort((a, b) => a.number.compareTo(b.number));
  final settled = <H2hRoundRef>[
    for (final round in robin)
      if (sheet.lockedRounds.contains(round.number) &&
          sheet.settledRounds.contains(round.number))
        round,
  ];
  return (
    placings: H2hLeaguePolicy.order(
      H2hLeaguePolicy.table(
        capacity: size,
        members: sheet.members,
        rounds: settled,
        scores: sheet.scores,
        turns: sheet.turns,
      ),
    ),
    complete: robin.length == size - 1 && settled.length == robin.length,
  );
}

/// Reads the finalists' figures and decides the final of [duel].
Future<Result<FriendDuelFinalDecision>> decideFriendDuelFinal({
  required FriendDuelSheetReader sheets,
  required FriendDuel duel,
  required UserId first,
  required UserId second,
}) async {
  final figures = await sheets.finalistsOf(
    duel: duel,
    players: <UserId>[first, second],
  );
  if (figures is Err<List<FriendDuelFinalist>>) {
    return Result.err(figures.error);
  }
  final byUser = <UserId, FriendDuelFinalist>{
    for (final figure in (figures as Ok<List<FriendDuelFinalist>>).value)
      figure.userId: figure,
  };
  final firstFigures = byUser[first];
  final secondFigures = byUser[second];
  if (firstFigures == null || secondFigures == null) {
    return const Result.err(
      AppError.invariant(
        'friend_duel.final_figures_missing',
        'The final has no figures for one of its players',
      ),
    );
  }
  return FriendDuelFinal.decide(first: firstFigures, second: secondFigures);
}

/// Where round [number] of [sheet] stands.
FriendDuelRoundStatus _roundStatus(FriendDuelSheet sheet, int number) {
  if (!sheet.lockedRounds.contains(number)) {
    return FriendDuelRoundStatus.upcoming;
  }
  return sheet.settledRounds.contains(number)
      ? FriendDuelRoundStatus.settled
      : FriendDuelRoundStatus.live;
}

/// A team room's table and whether all its round-robin rounds are settled.
typedef FriendDuelTeamTable = ({
  List<FriendDuelTeamStanding> placings,
  bool complete,
});

/// The table of a team room over its settled round-robin rounds
/// (`1 .. teams - 1`). The final never enters it. Shared by [GetFriendDuel]
/// and `AdvanceFriendDuels`, so both see the same finalists.
Result<FriendDuelTeamTable> friendDuelTeamTable({
  required FriendDuelSheet sheet,
  required List<FriendDuelTeam> teams,
  required Map<UserId, FriendDuelTeamId> playerTeams,
}) {
  final settled = <int>{
    for (final round in sheet.rounds)
      if (round.number >= 1 &&
          round.number < teams.length &&
          _roundStatus(sheet, round.number) == FriendDuelRoundStatus.settled)
        round.number,
  };
  final ranked = FriendDuelTeamScoring.table(
    teams: teams,
    rosters: playerTeams,
    settledRounds: settled,
    scores: sheet.scores,
    turns: sheet.turns,
  );
  if (ranked is Err<List<FriendDuelTeamStanding>>) {
    return Result.err(ranked.error);
  }
  return Result.ok((
    placings: (ranked as Ok<List<FriendDuelTeamStanding>>).value,
    complete: settled.length == teams.length - 1,
  ));
}

/// Reads the figures of the two finalist teams' players and decides the final
/// of the team room [duel].
Future<Result<FriendDuelTeamFinalDecision>> decideFriendDuelTeamFinal({
  required FriendDuelSheetReader sheets,
  required FriendDuel duel,
  required FriendDuelTeamStanding first,
  required FriendDuelTeamStanding second,
  required Map<UserId, FriendDuelTeamId> playerTeams,
}) async {
  final finalists = <UserId>[
    for (final team in <FriendDuelTeamId>[first.teamId, second.teamId])
      for (final entry in playerTeams.entries)
        if (entry.value == team) entry.key,
  ];
  final read = await sheets.finalistsOf(duel: duel, players: finalists);
  if (read is Err<List<FriendDuelFinalist>>) {
    return Result.err(read.error);
  }
  final figures = (read as Ok<List<FriendDuelFinalist>>).value;
  if (figures.length != finalists.length) {
    return const Result.err(
      AppError.invariant(
        'friend_duel.final_figures_missing',
        'The final has no figures for one of its players',
      ),
    );
  }
  return FriendDuelTeamScoring.decideFinal(
    first: FriendDuelTeamScoring.finalistOf(
      standing: first,
      rosters: playerTeams,
      figures: figures,
    ),
    second: FriendDuelTeamScoring.finalistOf(
      standing: second,
      rosters: playerTeams,
      figures: figures,
    ),
  );
}

/// Whether [sheet] holds each seat `0 .. size - 1` once, and each player once.
bool isCompleteFriendDuelDraw(FriendDuelSheet sheet, int size) {
  final slots = <int>{for (final member in sheet.members) member.slot};
  final users = <UserId>{for (final member in sheet.members) member.userId};
  return sheet.members.length == size &&
      slots.length == size &&
      users.length == size &&
      slots.every((slot) => slot >= 0 && slot < size);
}
