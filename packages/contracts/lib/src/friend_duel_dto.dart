/// Wire shapes of the friends' duel rooms (migration 0235): a room inside a
/// group where 10 to 20 members meet one another, one round at a time, under
/// the monthly head-to-head rules.
///
/// Every number is server-produced (Axioms 2/5): the client draws the table,
/// the rounds and the final, and never ranks, sums or decides anyone. A room
/// reuses [H2hStandingDto] and [H2hRoundViewDto] because it is played by the
/// league's own rules. Instants cross the wire as ISO-8601 UTC strings.
///
/// `status` carries the room's stored token: `gathering`, `awaiting_approval`,
/// `running`, `final`, `finished`, `cancelled` or `rejected`. Suspension and
/// deletion are not statuses: [FriendDuelDto.suspended] is a flag and a
/// deleted room is only ever sent to the owner ([OwnerFriendDuelDto]).
library;

import 'dart:convert';

import 'package:contracts/src/h2h_league_dto.dart';
import 'package:contracts/src/h2h_round_detail_dto.dart';

Map<String, Object?> _map(Object? raw) =>
    (raw! as Map<Object?, Object?>).cast<String, Object?>();

List<Map<String, Object?>> _maps(Object? raw) => [
  for (final e in (raw as List<Object?>?) ?? const <Object?>[]) _map(e),
];

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// The shared head-to-head DTOs carry no equality of their own, so lists of
// them are compared by what they put on the wire.
bool _sameWire(List<Map<String, Object?>> a, List<Map<String, Object?>> b) =>
    jsonEncode(a) == jsonEncode(b);

/// A room as the lists show it.
final class FriendDuelDto {
  /// Creates a room DTO.
  const FriendDuelDto({
    required this.id,
    required this.groupId,
    required this.name,
    required this.size,
    required this.status,
    required this.memberCount,
    required this.creatorId,
    required this.creatorName,
    required this.createdAt,
    this.approvedAt,
    this.suspended = false,
    this.isMember = false,
    this.championUserId,
    this.championName,
    this.mode = modeIndividual,
    this.teamSize,
    this.championTeamId,
    this.championTeamName,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory FriendDuelDto.fromJson(Map<String, Object?> json) {
    return FriendDuelDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      id: json['id']! as String,
      groupId: json['group_id']! as String,
      name: json['name']! as String,
      size: json['size']! as int,
      status: json['status']! as String,
      memberCount: json['member_count']! as int,
      creatorId: json['creator_id']! as String,
      creatorName: (json['creator_name'] as String?) ?? '',
      createdAt: json['created_at']! as String,
      approvedAt: json['approved_at'] as String?,
      suspended: (json['suspended'] as bool?) ?? false,
      isMember: (json['is_member'] as bool?) ?? false,
      championUserId: json['champion_user_id'] as String?,
      championName: json['champion_name'] as String?,
      mode: (json['mode'] as String?) ?? modeIndividual,
      teamSize: json['team_size'] as int?,
      championTeamId: json['champion_team_id'] as String?,
      championTeamName: json['champion_team_name'] as String?,
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The [mode] of a room whose players meet one another.
  static const String modeIndividual = 'individual';

  /// The [mode] of a room whose teams meet one another (migration 0242).
  static const String modeTeams = 'teams';

  /// The room id (UUID string).
  final String id;

  /// The group the room belongs to (UUID string).
  final String groupId;

  /// The room's name, 1 to 80 characters.
  final String name;

  /// The seats, counted in players: an even number from 10 to 20, or teams
  /// times [teamSize] in a team room.
  final int size;

  /// The room's stored status token (see the library notes).
  final String status;

  /// How many members have joined so far.
  final int memberCount;

  /// The member who created the room (UUID string).
  final String creatorId;

  /// The creator's display name, or empty when the server holds none.
  final String creatorName;

  /// When the room was created (UTC ISO-8601).
  final String createdAt;

  /// When the owner approved the room (UTC ISO-8601), or null before that.
  final String? approvedAt;

  /// True while the owner has suspended the room.
  final bool suspended;

  /// Whether the caller sits in the room.
  final bool isMember;

  /// The champion once the room is finished, or null.
  final String? championUserId;

  /// The champion's display name, or null with [championUserId].
  final String? championName;

  /// [modeIndividual] or [modeTeams].
  final String mode;

  /// Players per team of a team room, the leader included; null otherwise.
  final int? teamSize;

  /// The champion team once a team room is finished, or null.
  final String? championTeamId;

  /// The champion team's name, or null with [championTeamId].
  final String? championTeamName;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'id': id,
    'group_id': groupId,
    'name': name,
    'size': size,
    'status': status,
    'member_count': memberCount,
    'creator_id': creatorId,
    'creator_name': creatorName,
    'created_at': createdAt,
    if (approvedAt != null) 'approved_at': approvedAt,
    'suspended': suspended,
    'is_member': isMember,
    if (championUserId != null) 'champion_user_id': championUserId,
    if (championName != null) 'champion_name': championName,
    'mode': mode,
    if (teamSize != null) 'team_size': teamSize,
    if (championTeamId != null) 'champion_team_id': championTeamId,
    if (championTeamName != null) 'champion_team_name': championTeamName,
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelDto &&
      other.id == id &&
      other.groupId == groupId &&
      other.name == name &&
      other.size == size &&
      other.status == status &&
      other.memberCount == memberCount &&
      other.creatorId == creatorId &&
      other.creatorName == creatorName &&
      other.createdAt == createdAt &&
      other.approvedAt == approvedAt &&
      other.suspended == suspended &&
      other.isMember == isMember &&
      other.championUserId == championUserId &&
      other.championName == championName &&
      other.mode == mode &&
      other.teamSize == teamSize &&
      other.championTeamId == championTeamId &&
      other.championTeamName == championTeamName &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(
    id,
    groupId,
    name,
    size,
    status,
    memberCount,
    creatorId,
    creatorName,
    createdAt,
    approvedAt,
    suspended,
    isMember,
    championUserId,
    championName,
    mode,
    teamSize,
    championTeamId,
    championTeamName,
    schemaVersion,
  );
}

/// One player sitting in a room.
final class FriendDuelMemberDto {
  /// Creates a member DTO.
  const FriendDuelMemberDto({
    required this.userId,
    required this.displayName,
    required this.isCreator,
    this.avatarUrl,
    this.teamId,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory FriendDuelMemberDto.fromJson(Map<String, Object?> json) {
    return FriendDuelMemberDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      userId: json['user_id']! as String,
      displayName: (json['display_name'] as String?) ?? '',
      isCreator: (json['is_creator'] as bool?) ?? false,
      avatarUrl: json['avatar_url'] as String?,
      teamId: json['team_id'] as String?,
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The player (UUID string).
  final String userId;

  /// The player's display name, or empty when the server holds none.
  final String displayName;

  /// Whether the player created the room.
  final bool isCreator;

  /// The player's picture as a server-relative URL, or null.
  final String? avatarUrl;

  /// The player's team in a team room (UUID string); null otherwise.
  final String? teamId;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'user_id': userId,
    'display_name': displayName,
    'is_creator': isCreator,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
    if (teamId != null) 'team_id': teamId,
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelMemberDto &&
      other.userId == userId &&
      other.displayName == displayName &&
      other.isCreator == isCreator &&
      other.avatarUrl == avatarUrl &&
      other.teamId == teamId &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(
    userId,
    displayName,
    isCreator,
    avatarUrl,
    teamId,
    schemaVersion,
  );
}

// NKtmd04
/// One team of a team room. Its players are the members whose
/// [FriendDuelMemberDto.teamId] is [id].
final class FriendDuelTeamDto {
  /// Creates a team DTO.
  const FriendDuelTeamDto({
    required this.id,
    required this.name,
    required this.leaderId,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory FriendDuelTeamDto.fromJson(Map<String, Object?> json) {
    return FriendDuelTeamDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      id: json['id']! as String,
      name: json['name']! as String,
      leaderId: json['leader_id']! as String,
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The team id (UUID string).
  final String id;

  /// The team's name, 1 to 40 characters.
  final String name;

  /// The member who opened and fills the team (UUID string).
  final String leaderId;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'id': id,
    'name': name,
    'leader_id': leaderId,
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelTeamDto &&
      other.id == id &&
      other.name == name &&
      other.leaderId == leaderId &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(id, name, leaderId, schemaVersion);
}

/// The final of a room: the first of the table against the second.
final class FriendDuelFinalDto {
  /// Creates a final DTO.
  const FriendDuelFinalDto({
    required this.firstUserId,
    required this.firstName,
    required this.secondUserId,
    required this.secondName,
    this.winnerUserId,
    this.outcome,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory FriendDuelFinalDto.fromJson(Map<String, Object?> json) {
    return FriendDuelFinalDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      firstUserId: json['first_user_id']! as String,
      firstName: (json['first_name'] as String?) ?? '',
      secondUserId: json['second_user_id']! as String,
      secondName: (json['second_name'] as String?) ?? '',
      winnerUserId: json['winner_user_id'] as String?,
      outcome: json['outcome'] as String?,
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The player who finished first in the room's table (UUID string); the
  /// team's id in a team room.
  final String firstUserId;

  /// The first player's display name, or empty.
  final String firstName;

  /// The player who finished second in the room's table (UUID string); the
  /// team's id in a team room.
  final String secondUserId;

  /// The second player's display name, or empty.
  final String secondName;

  /// The winner (a team's id in a team room), or null while the final is
  /// undecided.
  final String? winnerUserId;

  /// How the final was decided once it is: `walkover`, `points`, `correct`,
  /// `monthly` or `table`; null while undecided. A team room's final is
  /// decided by `points`, `correct`, `total` or `table`.
  final String? outcome;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'first_user_id': firstUserId,
    'first_name': firstName,
    'second_user_id': secondUserId,
    'second_name': secondName,
    if (winnerUserId != null) 'winner_user_id': winnerUserId,
    if (outcome != null) 'outcome': outcome,
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelFinalDto &&
      other.firstUserId == firstUserId &&
      other.firstName == firstName &&
      other.secondUserId == secondUserId &&
      other.secondName == secondName &&
      other.winnerUserId == winnerUserId &&
      other.outcome == outcome &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(
    firstUserId,
    firstName,
    secondUserId,
    secondName,
    winnerUserId,
    outcome,
    schemaVersion,
  );
}

/// The room's page: the room, its players, the table and the caller's rounds.
final class FriendDuelSheetDto {
  /// Creates a sheet DTO.
  const FriendDuelSheetDto({
    required this.duel,
    required this.members,
    this.standings = const [],
    this.rounds = const [],
    this.finalMatch,
    this.teams = const [],
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory FriendDuelSheetDto.fromJson(Map<String, Object?> json) {
    final rawFinal = json['final'];
    return FriendDuelSheetDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      duel: FriendDuelDto.fromJson(_map(json['duel'])),
      members: [
        for (final m in _maps(json['members'])) FriendDuelMemberDto.fromJson(m),
      ],
      standings: [
        for (final s in _maps(json['standings'])) H2hStandingDto.fromJson(s),
      ],
      rounds: [
        for (final r in _maps(json['rounds'])) H2hRoundViewDto.fromJson(r),
      ],
      finalMatch: rawFinal == null
          ? null
          : FriendDuelFinalDto.fromJson(_map(rawFinal)),
      teams: [
        for (final t in _maps(json['teams'])) FriendDuelTeamDto.fromJson(t),
      ],
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The room.
  final FriendDuelDto duel;

  /// The players sitting in the room.
  final List<FriendDuelMemberDto> members;

  /// The room's table; empty before the owner approves the room. In a team
  /// room (`duel.mode` = `teams`) each line is a TEAM: [H2hStandingDto.userId]
  /// is the team's id, `displayName` its name, and `avatarUrl` is null.
  final List<H2hStandingDto> standings;

  /// The caller's own rounds. Empty for a reader who is not a player, and
  /// before approval. A round's opponent stays hidden until its first
  /// kickoff, as in the league ([H2hRoundViewDto.opponentHidden]). In a team
  /// room they are the caller's TEAM's rounds: `opponentUserId` and
  /// `opponentName` are the opponent team's id and name, and `opponentAbsent`
  /// is always false.
  final List<H2hRoundViewDto> rounds;

  /// The final, or null until the room reaches it. Sent under the key
  /// `final`, which Dart reserves. In a team room its two sides and its
  /// winner are teams, named by team id.
  final FriendDuelFinalDto? finalMatch;

  /// The teams of a team room; empty for an individual one.
  final List<FriendDuelTeamDto> teams;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'duel': duel.toJson(),
    'members': [for (final m in members) m.toJson()],
    'standings': [for (final s in standings) s.toJson()],
    'rounds': [for (final r in rounds) r.toJson()],
    if (finalMatch case final f?) 'final': f.toJson(),
    'teams': [for (final t in teams) t.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelSheetDto &&
      other.duel == duel &&
      _sameList(other.members, members) &&
      _sameWire(
        [for (final s in other.standings) s.toJson()],
        [for (final s in standings) s.toJson()],
      ) &&
      _sameWire(
        [for (final r in other.rounds) r.toJson()],
        [for (final r in rounds) r.toJson()],
      ) &&
      other.finalMatch == finalMatch &&
      _sameList(other.teams, teams) &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(
    duel,
    Object.hashAll(members),
    standings.length,
    rounds.length,
    finalMatch,
    Object.hashAll(teams),
    schemaVersion,
  );
}

// NKfdl17b
/// A group's rooms as a member lists them, in the order the server sends
/// them (newest first).
final class FriendDuelListDto {
  /// Creates a list DTO.
  const FriendDuelListDto({
    required this.duels,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field. A payload without `duels` is an empty
  /// list.
  factory FriendDuelListDto.fromJson(Map<String, Object?> json) {
    return FriendDuelListDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      duels: [for (final d in _maps(json['duels'])) FriendDuelDto.fromJson(d)],
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The rooms. Empty for a group that has none.
  final List<FriendDuelDto> duels;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'duels': [for (final d in duels) d.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelListDto &&
      _sameList(other.duels, duels) &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(Object.hashAll(duels), schemaVersion);
}

/// One round of a room as its player reads it, fixture by fixture
/// (`GET /groups/{id}/duels/{duelId}/rounds/{n}`). The fixtures are the public
/// league's own [H2hRoundFixtureDto] lines, picks included.
///
/// The opponent's pick of a fixture is the server's to reveal: it arrives
/// only once that fixture has kicked off, and until then
/// [H2hRoundFixtureDto.theirs] is null and [H2hRoundFixtureDto.theirsHidden]
/// is true. While the opponent is secret ([opponentHidden]) [opponentUserId]
/// is null and no pick of theirs is sent at all. The opponent's name and
/// picture come from the room's page, which already names every player.
final class FriendDuelRoundDto {
  /// Creates a round reading.
  const FriendDuelRoundDto({
    required this.round,
    required this.status,
    required this.fixtures,
    this.opponentUserId,
    this.opponentHidden = false,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field. A payload without `fixtures` has none.
  factory FriendDuelRoundDto.fromJson(Map<String, Object?> json) {
    return FriendDuelRoundDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      round: (json['round'] as int?) ?? 0,
      status: (json['status'] as String?) ?? 'upcoming',
      opponentUserId: json['opponent_user_id'] as String?,
      opponentHidden: (json['opponent_hidden'] as bool?) ?? false,
      fixtures: [
        for (final f in _maps(json['fixtures'])) H2hRoundFixtureDto.fromJson(f),
      ],
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The round's number inside the room; the final's is the room's size.
  final int round;

  /// `upcoming`, `live` or `settled`.
  final String status;

  /// The player's opponent, or null while the opponent is secret
  /// ([opponentHidden]) and when the player has none (a bye).
  final String? opponentUserId;

  /// True while the opponent is secret: no opponent, no pick of theirs.
  final bool opponentHidden;

  /// The round's fixtures, by kickoff.
  final List<H2hRoundFixtureDto> fixtures;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'round': round,
    'status': status,
    'opponent_user_id': opponentUserId,
    'opponent_hidden': opponentHidden,
    'fixtures': [for (final f in fixtures) f.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelRoundDto &&
      other.round == round &&
      other.status == status &&
      other.opponentUserId == opponentUserId &&
      other.opponentHidden == opponentHidden &&
      other.schemaVersion == schemaVersion &&
      _sameWire(
        [for (final f in other.fixtures) f.toJson()],
        [for (final f in fixtures) f.toJson()],
      );

  @override
  int get hashCode => Object.hash(
    round,
    status,
    opponentUserId,
    opponentHidden,
    schemaVersion,
    jsonEncode([for (final f in fixtures) f.toJson()]),
  );
}

// NKtmd09d6c
List<String> _idList(Object? raw) => [
  for (final id in (raw as List<Object?>?) ?? const <Object?>[]) id! as String,
];

/// One pick of one player of a team room on one fixture
/// ([FriendDuelTeamRoundFixtureDto.picks]).
final class FriendDuelPlayerPickDto {
  /// Creates a player's pick.
  const FriendDuelPlayerPickDto({required this.userId, required this.pick});

  /// Deserializes from a JSON map.
  factory FriendDuelPlayerPickDto.fromJson(Map<String, Object?> json) =>
      FriendDuelPlayerPickDto(
        userId: json['user_id']! as String,
        pick: H2hPickDto.fromJson(_map(json['pick'])),
      );

  /// The player who made the pick (UUID string).
  final String userId;

  /// The pick itself.
  final H2hPickDto pick;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {'user_id': userId, 'pick': pick.toJson()};

  @override
  bool operator ==(Object other) =>
      other is FriendDuelPlayerPickDto &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// One fixture of a round of a team room. Its fields are those of the public
/// league's [H2hRoundFixtureDto], except that the opponent's single pick
/// ([H2hRoundFixtureDto.theirs]) becomes [picks]: the picks of the player's
/// teammates and of the opposing team's players.
///
/// The server withholds [picks] until the fixture has kicked off: before it
/// [picks] is empty and [picksHidden] is true. Only players the round named
/// appear in it, and only those who made a pick.
final class FriendDuelTeamRoundFixtureDto {
  /// Creates a fixture line.
  const FriendDuelTeamRoundFixtureDto({
    required this.fixtureId,
    required this.homeTeam,
    required this.awayTeam,
    required this.state,
    required this.picksHidden,
    this.homeTeamId,
    this.awayTeamId,
    this.kickoffAt,
    this.homeGoals,
    this.awayGoals,
    this.mine,
    this.picks = const <FriendDuelPlayerPickDto>[],
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory FriendDuelTeamRoundFixtureDto.fromJson(Map<String, Object?> json) {
    final Object? mine = json['mine'];
    return FriendDuelTeamRoundFixtureDto(
      fixtureId: (json['fixture_id'] as String?) ?? '',
      homeTeam: (json['home_team'] as String?) ?? '',
      awayTeam: (json['away_team'] as String?) ?? '',
      homeTeamId: json['home_team_id'] as String?,
      awayTeamId: json['away_team_id'] as String?,
      kickoffAt: json['kickoff_at'] as String?,
      state: (json['state'] as String?) ?? 'not_started',
      homeGoals: json['home_goals'] as int?,
      awayGoals: json['away_goals'] as int?,
      mine: mine == null ? null : H2hPickDto.fromJson(_map(mine)),
      picks: [
        for (final p in _maps(json['picks']))
          FriendDuelPlayerPickDto.fromJson(p),
      ],
      picksHidden: (json['picks_hidden'] as bool?) ?? false,
    );
  }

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

  /// The kickoff, ISO-8601 UTC, or null when none is registered.
  final String? kickoffAt;

  /// `not_started`, `live`, `finished`, or `void`.
  final String state;

  /// The final home goals, once a result is recorded.
  final int? homeGoals;

  /// The final away goals, once a result is recorded.
  final int? awayGoals;

  /// The caller's own pick, or null when they did not predict it.
  final H2hPickDto? mine;

  /// The picks of the caller's teammates and of the opposing team's players
  /// who made one, teammates first; empty until the fixture has kicked off.
  final List<FriendDuelPlayerPickDto> picks;

  /// True while the others' picks are withheld because the fixture has not
  /// kicked off.
  final bool picksHidden;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'fixture_id': fixtureId,
    'home_team': homeTeam,
    'away_team': awayTeam,
    'home_team_id': homeTeamId,
    'away_team_id': awayTeamId,
    'kickoff_at': kickoffAt,
    'state': state,
    'home_goals': homeGoals,
    'away_goals': awayGoals,
    'mine': mine?.toJson(),
    'picks': [for (final p in picks) p.toJson()],
    'picks_hidden': picksHidden,
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelTeamRoundFixtureDto &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// One round of a team room as one of its players reads it, fixture by
/// fixture (`GET /groups/{id}/duels/{duelId}/rounds/{n}` on a team room).
///
/// Teams and players are named by id only: the room's page names every team
/// and every player ([FriendDuelTeamDto], [FriendDuelMemberDto.teamId]). While
/// the opposing team is secret ([opponentHidden]) [opponentTeamId] is null,
/// [opponentIds] is empty and no pick of theirs is sent. [teammateIds] leaves
/// the reader out.
final class FriendDuelTeamRoundDto {
  /// Creates a round reading.
  const FriendDuelTeamRoundDto({
    required this.round,
    required this.status,
    required this.teamId,
    required this.fixtures,
    this.opponentTeamId,
    this.opponentHidden = false,
    this.teammateIds = const <String>[],
    this.opponentIds = const <String>[],
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field. A payload without `fixtures` has none.
  factory FriendDuelTeamRoundDto.fromJson(Map<String, Object?> json) {
    return FriendDuelTeamRoundDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      round: (json['round'] as int?) ?? 0,
      status: (json['status'] as String?) ?? 'upcoming',
      teamId: json['team_id']! as String,
      opponentTeamId: json['opponent_team_id'] as String?,
      opponentHidden: (json['opponent_hidden'] as bool?) ?? false,
      teammateIds: _idList(json['teammate_ids']),
      opponentIds: _idList(json['opponent_ids']),
      fixtures: [
        for (final f in _maps(json['fixtures']))
          FriendDuelTeamRoundFixtureDto.fromJson(f),
      ],
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The round's number inside the room; the final's is the number of teams.
  final int round;

  /// `upcoming`, `live` or `settled`.
  final String status;

  /// The reader's team (UUID string).
  final String teamId;

  /// The team faced, or null while it is secret ([opponentHidden]) and when
  /// the team has none.
  final String? opponentTeamId;

  /// True while the opposing team is secret.
  final bool opponentHidden;

  /// The reader's teammates, without him (UUID strings).
  final List<String> teammateIds;

  /// The players of the opposing team; empty while it is not named.
  final List<String> opponentIds;

  /// The round's fixtures, by kickoff.
  final List<FriendDuelTeamRoundFixtureDto> fixtures;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'round': round,
    'status': status,
    'team_id': teamId,
    'opponent_team_id': opponentTeamId,
    'opponent_hidden': opponentHidden,
    'teammate_ids': teammateIds,
    'opponent_ids': opponentIds,
    'fixtures': [for (final f in fixtures) f.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelTeamRoundDto &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// The body of `POST /groups/{id}/duels`: a new room.
final class CreateFriendDuelRequestDto {
  /// Creates a create-room request.
  const CreateFriendDuelRequestDto({
    required this.name,
    required this.size,
    this.mode = FriendDuelDto.modeIndividual,
    this.teamSize,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory CreateFriendDuelRequestDto.fromJson(Map<String, Object?> json) {
    return CreateFriendDuelRequestDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      name: json['name']! as String,
      size: json['size']! as int,
      mode: (json['mode'] as String?) ?? FriendDuelDto.modeIndividual,
      teamSize: json['team_size'] as int?,
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The room's name, 1 to 80 characters.
  final String name;

  /// The seats, counted in players: an even number from 10 to 20, or teams
  /// times [teamSize] for a team room.
  final int size;

  /// [FriendDuelDto.modeIndividual] or [FriendDuelDto.modeTeams].
  final String mode;

  /// Players per team of a team room; null otherwise.
  final int? teamSize;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'name': name,
    'size': size,
    'mode': mode,
    if (teamSize != null) 'team_size': teamSize,
  };

  @override
  bool operator ==(Object other) =>
      other is CreateFriendDuelRequestDto &&
      other.name == name &&
      other.size == size &&
      other.mode == mode &&
      other.teamSize == teamSize &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(name, size, mode, teamSize, schemaVersion);
}

/// A room as the owner's list shows it: any group's room, deleted ones too.
final class OwnerFriendDuelDto {
  /// Creates an owner-list row.
  const OwnerFriendDuelDto({
    required this.duel,
    required this.groupName,
    this.deletedAt,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory OwnerFriendDuelDto.fromJson(Map<String, Object?> json) {
    return OwnerFriendDuelDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      duel: FriendDuelDto.fromJson(_map(json['duel'])),
      groupName: (json['group_name'] as String?) ?? '',
      deletedAt: json['deleted_at'] as String?,
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The room.
  final FriendDuelDto duel;

  /// The name of the group the room belongs to, or empty.
  final String groupName;

  /// When the owner deleted the room (UTC ISO-8601), or null while it stands.
  final String? deletedAt;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'duel': duel.toJson(),
    'group_name': groupName,
    if (deletedAt != null) 'deleted_at': deletedAt,
  };

  @override
  bool operator ==(Object other) =>
      other is OwnerFriendDuelDto &&
      other.duel == duel &&
      other.groupName == groupName &&
      other.deletedAt == deletedAt &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(duel, groupName, deletedAt, schemaVersion);
}

// NKfdl20a
/// Every room of every group as the owner lists them, in the order the
/// server sends them (newest first, deleted and suspended rooms included).
final class OwnerFriendDuelListDto {
  /// Creates an owner list DTO.
  const OwnerFriendDuelListDto({
    required this.duels,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field. A payload without `duels` is an empty
  /// list.
  factory OwnerFriendDuelListDto.fromJson(Map<String, Object?> json) {
    return OwnerFriendDuelListDto(
      schemaVersion: (json['schema_version'] as int?) ?? 1,
      duels: [
        for (final d in _maps(json['duels'])) OwnerFriendDuelDto.fromJson(d),
      ],
    );
  }

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The rooms. Empty when no group has opened one.
  final List<OwnerFriendDuelDto> duels;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'duels': [for (final d in duels) d.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is OwnerFriendDuelListDto &&
      _sameList(other.duels, duels) &&
      other.schemaVersion == schemaVersion;

  @override
  int get hashCode => Object.hash(Object.hashAll(duels), schemaVersion);
}
