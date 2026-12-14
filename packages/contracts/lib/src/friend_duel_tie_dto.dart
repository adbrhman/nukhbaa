/// Wire shapes of the two-leg knockout of a team room (migration 0244) and of
/// the balance of its teams.
///
/// Every number is server-produced (Axioms 2/5): the client draws the ties and
/// the balance, and never sums, compares or decides anything. Teams are named
/// by id only, because the room's page already names every team.
library;

import 'dart:convert';

Map<String, Object?> _map(Object? raw) =>
    (raw! as Map<Object?, Object?>).cast<String, Object?>();

List<Map<String, Object?>> _maps(Object? raw) => [
  for (final e in (raw as List<Object?>?) ?? const <Object?>[]) _map(e),
];

// NKtlg06
/// One leg of a tie: legs 1 and 2, and 3 for the extra time.
final class FriendDuelTieLegDto {
  /// Creates a leg.
  const FriendDuelTieLegDto({
    required this.legNo,
    required this.round,
    this.hostTeamId,
    this.firstPoints,
    this.secondPoints,
  });

  /// Deserializes from a JSON map.
  factory FriendDuelTieLegDto.fromJson(Map<String, Object?> json) =>
      FriendDuelTieLegDto(
        legNo: json['leg_no']! as int,
        round: json['round']! as int,
        hostTeamId: json['host_team_id'] as String?,
        firstPoints: json['first_points'] as int?,
        secondPoints: json['second_points'] as int?,
      );

  /// 1, 2 or 3 (the extra time).
  final int legNo;

  /// The room round the leg is played in.
  final int round;

  /// The host team (UUID string); null for the extra time.
  final String? hostTeamId;

  /// The first team's points; null until the leg is settled.
  final int? firstPoints;

  /// The second team's points; null until the leg is settled.
  final int? secondPoints;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'leg_no': legNo,
    'round': round,
    if (hostTeamId != null) 'host_team_id': hostTeamId,
    if (firstPoints != null) 'first_points': firstPoints,
    if (secondPoints != null) 'second_points': secondPoints,
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelTieLegDto &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// One tie of one stage, with its legs.
final class FriendDuelTieDto {
  /// Creates a tie.
  const FriendDuelTieDto({
    required this.id,
    required this.stage,
    required this.place,
    required this.firstTeamId,
    this.secondTeamId,
    this.firstTotal = 0,
    this.secondTotal = 0,
    this.winnerTeamId,
    this.decidedBy,
    this.legs = const <FriendDuelTieLegDto>[],
  });

  /// Deserializes from a JSON map. A payload without `legs` has none.
  factory FriendDuelTieDto.fromJson(Map<String, Object?> json) =>
      FriendDuelTieDto(
        id: json['id']! as String,
        stage: json['stage']! as int,
        place: json['place']! as int,
        firstTeamId: json['first_team_id']! as String,
        secondTeamId: json['second_team_id'] as String?,
        firstTotal: (json['first_total'] as int?) ?? 0,
        secondTotal: (json['second_total'] as int?) ?? 0,
        winnerTeamId: json['winner_team_id'] as String?,
        decidedBy: json['decided_by'] as String?,
        legs: [
          for (final leg in _maps(json['legs']))
            FriendDuelTieLegDto.fromJson(leg),
        ],
      );

  /// The tie (UUID string).
  final String id;

  /// 1-based stage of the knockout; the last one is the final.
  final int stage;

  /// 0-based place inside the stage.
  final int place;

  /// The first team (UUID string).
  final String firstTeamId;

  /// The second team (UUID string); null for a bye.
  final String? secondTeamId;

  /// The first team's points over the settled legs 1 and 2.
  final int firstTotal;

  /// The second team's points over the settled legs 1 and 2.
  final int secondTotal;

  /// Who goes through; null while the tie is open.
  final String? winnerTeamId;

  /// `aggregate`, `extra_time`, `tiebreak` or `bye`; null while the tie is
  /// open.
  final String? decidedBy;

  /// The legs, by leg number; none for a bye.
  final List<FriendDuelTieLegDto> legs;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'id': id,
    'stage': stage,
    'place': place,
    'first_team_id': firstTeamId,
    if (secondTeamId != null) 'second_team_id': secondTeamId,
    'first_total': firstTotal,
    'second_total': secondTotal,
    if (winnerTeamId != null) 'winner_team_id': winnerTeamId,
    if (decidedBy != null) 'decided_by': decidedBy,
    'legs': [for (final leg in legs) leg.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelTieDto &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// Every tie of a team room, by stage then place.
final class FriendDuelTiesDto {
  /// Creates the ties of a room.
  const FriendDuelTiesDto({
    required this.stageCount,
    this.ties = const <FriendDuelTieDto>[],
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field. A payload without `ties` has none.
  factory FriendDuelTiesDto.fromJson(Map<String, Object?> json) =>
      FriendDuelTiesDto(
        schemaVersion: (json['schema_version'] as int?) ?? 1,
        stageCount: (json['stage_count'] as int?) ?? 0,
        ties: [
          for (final tie in _maps(json['ties'])) FriendDuelTieDto.fromJson(tie),
        ],
      );

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// Stages of the knockout, the final included.
  final int stageCount;

  /// The drawn ties; empty before the first draw.
  final List<FriendDuelTieDto> ties;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'stage_count': stageCount,
    'ties': [for (final tie in ties) tie.toJson()],
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelTiesDto &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// How even the teams of a room are.
final class FriendDuelBalanceDto {
  /// Creates a balance.
  const FriendDuelBalanceDto({
    required this.percent,
    required this.unbalanced,
    required this.weakestTeamId,
    required this.strongestTeamId,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, defaulting [schemaVersion] for legacy
  /// payloads that predate the field.
  factory FriendDuelBalanceDto.fromJson(Map<String, Object?> json) =>
      FriendDuelBalanceDto(
        schemaVersion: (json['schema_version'] as int?) ?? 1,
        percent: json['percent']! as int,
        unbalanced: json['unbalanced']! as bool,
        weakestTeamId: json['weakest_team_id']! as String,
        strongestTeamId: json['strongest_team_id']! as String,
      );

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The weakest team's strength as a percentage of the strongest's, 0 to
  /// 100.
  final int percent;

  /// Whether the server asks for a warning and an explicit confirmation.
  final bool unbalanced;

  /// The team of the least strength (UUID string).
  final String weakestTeamId;

  /// The team of the most strength (UUID string).
  final String strongestTeamId;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'percent': percent,
    'unbalanced': unbalanced,
    'weakest_team_id': weakestTeamId,
    'strongest_team_id': strongestTeamId,
  };

  @override
  bool operator ==(Object other) =>
      other is FriendDuelBalanceDto &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}
