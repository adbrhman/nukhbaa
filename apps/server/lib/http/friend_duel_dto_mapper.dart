/// Projects the friend duel readings onto their versioned wire shapes
/// (docs/handoff/friends-duels-plan.md, fdl16c), in one place, so the
/// players' and the owner's routes shape a room identically.
///
/// Every number is echoed as the policy and the stores produced it
/// (Axioms 2/5). A name the profile reader did not return is sent empty.
library;

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:server/http/avatar_url.dart';
import 'package:server/http/h2h_league_dto_mapper.dart';

// NKfdl16c
/// A room as the lists show it. [profiles] names its creator and champion.
/// [championTeamId] and [championTeamName] are the champion team of a
/// finished team room.
FriendDuelDto friendDuelToDto(
  FriendDuel duel, {
  required int memberCount,
  required bool isMember,
  required Map<UserId, WeeklyLeagueMemberProfile> profiles,
  UserId? championId,
  FriendDuelTeamId? championTeamId,
  String? championTeamName,
}) => FriendDuelDto(
  id: duel.id.value,
  groupId: duel.groupId.value,
  name: duel.name,
  size: duel.size,
  status: duel.status.wireValue,
  memberCount: memberCount,
  creatorId: duel.creatorId.value,
  creatorName: _nameOf(duel.creatorId, profiles),
  createdAt: duel.createdAt.toUtc().toIso8601String(),
  approvedAt: duel.approvedAt?.toUtc().toIso8601String(),
  suspended: duel.isSuspended,
  isMember: isMember,
  championUserId: championId?.value,
  championName: championId == null ? null : _nameOf(championId, profiles),
  mode: duel.mode.wireValue,
  teamSize: duel.teamSize,
  championTeamId: championTeamId?.value,
  championTeamName: championTeamName,
);

/// One row of a group member's list.
FriendDuelDto friendDuelListingToDto(
  FriendDuelListing listing,
  Map<UserId, WeeklyLeagueMemberProfile> profiles,
) => friendDuelToDto(
  listing.duel,
  memberCount: listing.memberCount,
  isMember: listing.viewerSeated,
  championId: listing.championId,
  profiles: profiles,
  championTeamId: listing.championTeamId,
  championTeamName: listing.championTeamName,
);

/// One row of the owner's list. The list does not say whether the owner sits
/// in the room, so `isMember` stays false.
OwnerFriendDuelDto ownerFriendDuelToDto(
  FriendDuelOverview overview,
  Map<UserId, WeeklyLeagueMemberProfile> profiles,
) => OwnerFriendDuelDto(
  duel: friendDuelToDto(
    overview.duel,
    memberCount: overview.memberCount,
    isMember: false,
    championId: overview.championId,
    profiles: profiles,
    championTeamId: overview.championTeamId,
    championTeamName: overview.championTeamName,
  ),
  groupName: overview.groupName,
  deletedAt: overview.duel.deletedAt?.toUtc().toIso8601String(),
);

/// The room's page. The champion of a finished room is the one stored when
/// the server finished it ([FriendDuelReading.championId]), the same one the
/// lists name; the final's winner is the decision as this reading computed it.
///
/// A team room also sends its [FriendDuelReading.teams] and each player's
/// team ([FriendDuelReading.playerTeams]). An approved one sends its table,
/// rounds and final between TEAMS ([FriendDuelReading.teamPlacings],
/// `teamRounds` and `teamFinal`) in the same wire shapes, carrying the team's
/// id and name where a player's would be, and its stored champion team in
/// `duel`. An individual room sends none of this.
FriendDuelSheetDto friendDuelSheetToDto(FriendDuelReading reading) {
  final duel = reading.duel;
  final profiles = reading.profiles;
  final finalMatch = reading.finalMatch;
  final isTeams = duel.mode == FriendDuelMode.teams;
  final teamNames = <FriendDuelTeamId, String>{
    for (final team in reading.teams) team.id: team.name,
  };
  final championTeam = reading.championTeamId;
  final individualFinal = finalMatch == null
      ? null
      : FriendDuelFinalDto(
          firstUserId: finalMatch.first.value,
          firstName: _nameOf(finalMatch.first, profiles),
          secondUserId: finalMatch.second.value,
          secondName: _nameOf(finalMatch.second, profiles),
          winnerUserId: finalMatch.decision?.winner.value,
          outcome: finalMatch.decision?.outcome.name,
        );
  return FriendDuelSheetDto(
    duel: friendDuelToDto(
      duel,
      memberCount: reading.members.length,
      isMember: reading.isMember,
      championId: reading.championId,
      profiles: profiles,
      championTeamId: championTeam,
      championTeamName: championTeam == null
          ? null
          : _teamNameOf(championTeam, teamNames),
    ),
    members: [
      for (final userId in reading.members)
        FriendDuelMemberDto(
          userId: userId.value,
          displayName: _nameOf(userId, profiles),
          isCreator: userId == duel.creatorId,
          avatarUrl: _avatarUrlOf(userId, profiles),
          teamId: reading.playerTeams[userId]?.value,
        ),
    ],
    standings: isTeams
        ? [
            for (final placing in reading.teamPlacings)
              _teamStandingToDto(placing, reading, teamNames),
          ]
        : [
            for (final placing in reading.placings)
              _standingToDto(placing, reading),
          ],
    rounds: isTeams
        ? [
            for (final view in reading.teamRounds)
              _teamRoundToDto(view, teamNames),
          ]
        : [for (final view in reading.rounds) _roundToDto(view, profiles)],
    finalMatch: isTeams
        ? _teamFinalToDto(reading.teamFinal, teamNames)
        : individualFinal,
    teams: [
      for (final team in reading.teams)
        FriendDuelTeamDto(
          id: team.id.value,
          name: team.name,
          leaderId: team.leaderId.value,
        ),
    ],
  );
}

H2hStandingDto _standingToDto(H2hPlacing placing, FriendDuelReading reading) {
  final standing = placing.standing;
  final matches = [...standing.matches]
    ..sort((a, b) => a.round.compareTo(b.round));
  final recent = matches.length > h2hFormLength
      ? matches.sublist(matches.length - h2hFormLength)
      : matches;
  return H2hStandingDto(
    rank: placing.rank,
    userId: standing.userId.value,
    displayName: _nameOf(standing.userId, reading.profiles),
    played: standing.played,
    won: standing.won,
    drawn: standing.drawn,
    lost: standing.lost,
    leaguePoints: standing.leaguePoints,
    pointsFor: standing.pointsFor,
    exactCount: standing.exactCount,
    form: [for (final match in recent) match.result.wireName],
    isMe: standing.userId == reading.readerId,
    avatarUrl: _avatarUrlOf(standing.userId, reading.profiles),
  );
}

H2hRoundViewDto _roundToDto(
  FriendDuelRoundView view,
  Map<UserId, WeeklyLeagueMemberProfile> profiles,
) {
  final opponent = view.opponentId;
  final match = view.match;
  return H2hRoundViewDto(
    round: view.round,
    day: isoDayOf(view.day),
    status: view.status.name,
    fixtureCount: view.fixtureCount,
    opponentUserId: opponent?.value,
    opponentName: opponent == null ? null : _nameOf(opponent, profiles),
    opponentAvatarUrl: opponent == null
        ? null
        : _avatarUrlOf(opponent, profiles),
    myPoints: match?.points ?? view.ownPoints,
    opponentPoints: match?.opponentPoints,
    result: friendDuelShownResultOf(view)?.wireName,
    firstKickoff: view.firstKickoff?.toUtc().toIso8601String(),
    opponentHidden: view.opponentHidden,
    revealsAt: view.revealsAt?.toUtc().toIso8601String(),
    // Settled rounds only: a room names the opponent at the first kickoff,
    // so saying he is absent in a live round would tell that he holds no
    // prediction on the fixtures still to come.
    opponentAbsent:
        view.status == FriendDuelRoundStatus.settled &&
        match != null &&
        match.present &&
        !match.opponentPresent,
  );
}

// NKtmd09d4
/// One line of a team room's table. `user_id` carries the TEAM's id and
/// `display_name` its name, taken from [teamNames]: a team id is never turned
/// into a [UserId], which would look its name up in the players' profiles and
/// find none (docs/handoff/friends-duels-plan.md, section 78). `is_me` marks
/// the reader's own team; a team has no picture.
H2hStandingDto _teamStandingToDto(
  FriendDuelTeamStanding standing,
  FriendDuelReading reading,
  Map<FriendDuelTeamId, String> teamNames,
) {
  final matches = [...standing.matches]
    ..sort((a, b) => a.round.compareTo(b.round));
  final recent = matches.length > h2hFormLength
      ? matches.sublist(matches.length - h2hFormLength)
      : matches;
  return H2hStandingDto(
    rank: standing.rank,
    userId: standing.teamId.value,
    displayName: _teamNameOf(standing.teamId, teamNames),
    played: matches.length,
    won: standing.won,
    drawn: standing.drawn,
    lost: standing.lost,
    leaguePoints: standing.leaguePoints,
    pointsFor: standing.pointsFor,
    exactCount: standing.exactCount,
    form: [for (final match in recent) match.result.wireName],
    isMe: reading.playerTeams[reading.readerId] == standing.teamId,
  );
}

/// One round of a team room as one of its players sees it. The opponent
/// team, the figures and the result come from the match alone, which the
/// reading withholds while the opponent is secret; the opponent is named by
/// its team id and name. A team has no absentee: its missing players add
/// zero.
H2hRoundViewDto _teamRoundToDto(
  FriendDuelTeamRoundView view,
  Map<FriendDuelTeamId, String> teamNames,
) {
  final match = view.match;
  final opponent = view.opponentId ?? match?.opponentId;
  return H2hRoundViewDto(
    round: view.round,
    day: isoDayOf(view.day),
    status: view.status.name,
    fixtureCount: view.fixtureCount,
    opponentUserId: opponent?.value,
    opponentName: opponent == null ? null : _teamNameOf(opponent, teamNames),
    myPoints: match?.points ?? view.ownPoints,
    opponentPoints: match?.opponentPoints.toDouble(),
    result: match?.result.wireName,
    firstKickoff: view.firstKickoff?.toUtc().toIso8601String(),
    opponentHidden: view.opponentHidden,
    revealsAt: view.revealsAt?.toUtc().toIso8601String(),
  );
}

/// The final of a team room: the two finalists and the winner are teams.
FriendDuelFinalDto? _teamFinalToDto(
  FriendDuelTeamFinalView? finalMatch,
  Map<FriendDuelTeamId, String> teamNames,
) {
  if (finalMatch == null) {
    return null;
  }
  return FriendDuelFinalDto(
    firstUserId: finalMatch.first.value,
    firstName: _teamNameOf(finalMatch.first, teamNames),
    secondUserId: finalMatch.second.value,
    secondName: _teamNameOf(finalMatch.second, teamNames),
    winnerUserId: (finalMatch.decision?.winner ?? finalMatch.winner)?.value,
    outcome: finalMatch.decision?.outcome.name,
  );
}

String _teamNameOf(
  FriendDuelTeamId teamId,
  Map<FriendDuelTeamId, String> names,
) => names[teamId] ?? '';

// NKfdl26b3c
/// One round of a room, fixture by fixture. What is withheld was withheld by
/// `GetFriendDuelRound`; nothing is decided here.
FriendDuelRoundDto friendDuelRoundToDto(FriendDuelRoundPicks picks) =>
    FriendDuelRoundDto(
      round: picks.round,
      status: picks.status.name,
      opponentUserId: picks.opponentId?.value,
      opponentHidden: picks.opponentHidden,
      fixtures: [
        for (final fixture in picks.fixtures) _roundFixtureToDto(fixture),
      ],
    );

H2hRoundFixtureDto _roundFixtureToDto(FriendDuelRoundFixture fixture) {
  final mine = fixture.mine;
  final theirs = fixture.theirs;
  return H2hRoundFixtureDto(
    fixtureId: fixture.fixtureId,
    homeTeam: fixture.homeTeam,
    awayTeam: fixture.awayTeam,
    homeTeamId: fixture.homeTeamId,
    awayTeamId: fixture.awayTeamId,
    kickoffAt: fixture.kickoffAt?.toUtc().toIso8601String(),
    state: fixture.state.wireName,
    homeGoals: fixture.homeGoals,
    awayGoals: fixture.awayGoals,
    mine: mine == null ? null : _pickToDto(mine),
    theirs: theirs == null ? null : _pickToDto(theirs),
    theirsHidden: fixture.theirsHidden,
  );
}

H2hPickDto _pickToDto(H2hFixturePick pick) => H2hPickDto(
  homeGoals: pick.homeGoals,
  awayGoals: pick.awayGoals,
  isDouble: pick.isDouble,
  points: pick.points,
  exact: pick.exact,
);

// NKtmd09d6c
/// One round of a team room, fixture by fixture. What is withheld was
/// withheld by `GetFriendDuelRound`; nothing is decided here. Teams and
/// players go by id: the room's page names them.
FriendDuelTeamRoundDto friendDuelTeamRoundToDto(
  FriendDuelTeamRoundPicks picks,
) {
  final order = <UserId>[...picks.teammates, ...picks.opponents];
  return FriendDuelTeamRoundDto(
    round: picks.round,
    status: picks.status.name,
    teamId: picks.teamId.value,
    opponentTeamId: picks.opponentTeamId?.value,
    opponentHidden: picks.opponentHidden,
    teammateIds: [for (final player in picks.teammates) player.value],
    opponentIds: [for (final player in picks.opponents) player.value],
    fixtures: [
      for (final fixture in picks.fixtures)
        _teamRoundFixtureToDto(fixture, order),
    ],
  );
}

FriendDuelTeamRoundFixtureDto _teamRoundFixtureToDto(
  FriendDuelTeamRoundFixture fixture,
  List<UserId> order,
) {
  final mine = fixture.mine;
  final shown = <FriendDuelPlayerPickDto>[];
  for (final player in order) {
    final pick = fixture.picks[player];
    if (pick != null) {
      shown.add(
        FriendDuelPlayerPickDto(userId: player.value, pick: _pickToDto(pick)),
      );
    }
  }
  return FriendDuelTeamRoundFixtureDto(
    fixtureId: fixture.fixtureId,
    homeTeam: fixture.homeTeam,
    awayTeam: fixture.awayTeam,
    homeTeamId: fixture.homeTeamId,
    awayTeamId: fixture.awayTeamId,
    kickoffAt: fixture.kickoffAt?.toUtc().toIso8601String(),
    state: fixture.state.wireName,
    homeGoals: fixture.homeGoals,
    awayGoals: fixture.awayGoals,
    mine: mine == null ? null : _pickToDto(mine),
    picks: shown,
    picksHidden: fixture.picksHidden,
  );
}

String _nameOf(
  UserId userId,
  Map<UserId, WeeklyLeagueMemberProfile> profiles,
) => profiles[userId]?.displayName ?? '';

String? _avatarUrlOf(
  UserId userId,
  Map<UserId, WeeklyLeagueMemberProfile> profiles,
) {
  final updatedAt = profiles[userId]?.avatarUpdatedAt;
  if (updatedAt == null) {
    return null;
  }
  return avatarUrlOf(userId: userId, updatedAt: updatedAt);
}

// NKtlg10e1
/// How even the teams of a room are.
FriendDuelBalanceDto friendDuelBalanceToDto(FriendDuelBalance balance) =>
    FriendDuelBalanceDto(
      percent: balance.percent,
      unbalanced: balance.isUnbalanced,
      weakestTeamId: balance.weakest.value,
      strongestTeamId: balance.strongest.value,
    );

// NKtlg07b
/// The knockout of a team room. The totals are the use-case's.
FriendDuelTiesDto friendDuelTiesToDto(FriendDuelTiesReading reading) =>
    FriendDuelTiesDto(
      stageCount: reading.stageCount,
      ties: [
        for (final view in reading.ties)
          FriendDuelTieDto(
            id: view.tie.id.value,
            stage: view.tie.stage,
            place: view.tie.place,
            firstTeamId: view.tie.firstTeamId.value,
            secondTeamId: view.tie.secondTeamId?.value,
            firstTotal: view.firstTotal,
            secondTotal: view.secondTotal,
            winnerTeamId: view.tie.winnerTeamId?.value,
            decidedBy: view.tie.decidedBy?.code,
            legs: [
              for (final leg in view.tie.legs)
                FriendDuelTieLegDto(
                  legNo: leg.legNo,
                  round: leg.roundNo,
                  hostTeamId: leg.hostTeamId?.value,
                  firstPoints: leg.firstPoints,
                  secondPoints: leg.secondPoints,
                ),
            ],
          ),
      ],
    );
