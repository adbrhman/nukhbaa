/// Wire shapes of the daily duels of a `duels` group (migration 0245,
/// sqd08e): the duels of one written day (`GET /groups/{id}/duels-day/{day}`)
/// and the standings of one cycle (`GET /groups/{id}/duels-standings`).
///
/// Every number is server-produced (Axioms 2/5): the points and the results
/// are the ones stored when the day was decided, never worked out again, so
/// the wire can never disagree with the days it came from. A member who left
/// the group keeps their line or their duel but has no name: the name fields
/// are decoration and are absent then. Days are Riyadh days written
/// `YYYY-MM-DD`.
library;

/// One duel of a written day, with the names of its two members.
final class GroupDuelDayPairDto {
  /// Creates the pair.
  const GroupDuelDayPairDto({
    required this.first,
    required this.second,
    required this.firstPoints,
    required this.secondPoints,
    required this.result,
    this.firstName,
    this.secondName,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory GroupDuelDayPairDto.fromJson(Map<String, Object?> json) =>
      GroupDuelDayPairDto(
        first: (json['first'] as String?) ?? '',
        firstName: json['first_name'] as String?,
        firstPoints: (json['first_points'] as int?) ?? 0,
        second: (json['second'] as String?) ?? '',
        secondName: json['second_name'] as String?,
        secondPoints: (json['second_points'] as int?) ?? 0,
        result: (json['result'] as String?) ?? resultDraw,
      );

  /// The stored token of a duel the first member won.
  static const String resultFirstWins = 'first_wins';

  /// The stored token of a duel the second member won.
  static const String resultSecondWins = 'second_wins';

  /// The stored token of a level duel.
  static const String resultDraw = 'draw';

  /// The member listed first.
  final String first;

  /// The first member's display name; null when the member has none or has
  /// left the group.
  final String? firstName;

  /// The first member's points that day, as stored.
  final int firstPoints;

  /// The member listed second.
  final String second;

  /// The second member's display name; null when the member has none or has
  /// left the group.
  final String? secondName;

  /// The second member's points that day, as stored.
  final int secondPoints;

  /// How the duel ended, as stored: one of [resultFirstWins],
  /// [resultSecondWins] or [resultDraw].
  final String result;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => <String, Object?>{
    'first': first,
    if (firstName != null) 'first_name': firstName,
    'first_points': firstPoints,
    'second': second,
    if (secondName != null) 'second_name': secondName,
    'second_points': secondPoints,
    'result': result,
  };
}

/// One day of a duels group as it was written: settled with its duels, or
/// cancelled with none.
final class GroupDuelDayDto {
  /// Creates the day.
  const GroupDuelDayDto({
    required this.cycleNo,
    required this.rosterSize,
    required this.day,
    required this.status,
    required this.duels,
    this.dayNo,
    this.resting,
    this.restingName,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory GroupDuelDayDto.fromJson(Map<String, Object?> json) =>
      GroupDuelDayDto(
        schemaVersion: (json['schema_version'] as int?) ?? 1,
        cycleNo: (json['cycle_no'] as int?) ?? 0,
        rosterSize: (json['roster_size'] as int?) ?? 0,
        day: (json['day'] as String?) ?? '',
        status: (json['status'] as String?) ?? statusSettled,
        dayNo: json['day_no'] as int?,
        resting: json['resting'] as String?,
        restingName: json['resting_name'] as String?,
        duels: <GroupDuelDayPairDto>[
          for (final Object? d in (json['duels'] as List<Object?>?) ?? [])
            if (d is Map<String, Object?>) GroupDuelDayPairDto.fromJson(d),
        ],
      );

  /// The stored token of a day that was played.
  static const String statusSettled = 'settled';

  /// The stored token of a day none of whose matches was settled.
  static const String statusCancelled = 'cancelled';

  /// NKsqd10m1: who meets whom today, before the day is decided. Never
  /// stored; the points of its duels mean nothing.
  static const String statusUpcoming = 'upcoming';

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The 1-based number of the cycle the day belongs to.
  final int cycleNo;

  /// How many members the cycle's frozen roster has.
  final int rosterSize;

  /// The Riyadh day, `YYYY-MM-DD`.
  final String day;

  /// Settled or cancelled: one of [statusSettled], [statusCancelled].
  final String status;

  /// The 0-based number among the settled days of the cycle; null when the
  /// day is cancelled.
  final int? dayNo;

  /// The member with no opponent that day (an odd roster); null otherwise.
  final String? resting;

  /// The resting member's display name; null when none is known.
  final String? restingName;

  /// The duels of the day; empty when the day is cancelled.
  final List<GroupDuelDayPairDto> duels;

  /// The schema version the server wrote.
  final int schemaVersion;

  /// Whether the day was cancelled: it counts for nobody and has no number.
  bool get isCancelled => status == statusCancelled;

  /// NKsqd10m2: whether the day is still to be played.
  bool get isUpcoming => status == statusUpcoming;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => <String, Object?>{
    'schema_version': schemaVersion,
    'cycle_no': cycleNo,
    'roster_size': rosterSize,
    'day': day,
    'status': status,
    if (dayNo != null) 'day_no': dayNo,
    if (resting != null) 'resting': resting,
    if (restingName != null) 'resting_name': restingName,
    'duels': <Object?>[for (final GroupDuelDayPairDto d in duels) d.toJson()],
  };
}

/// A member's latest settled duel of the cycle, from that member's side.
///
/// Server-produced (Axioms 2/5): echoed from the stored duels the standings
/// are counted from, so it can never disagree with them. The opponent's name
/// is decoration and is absent when the opponent has none or has left the
/// group.
final class GroupDuelLastDuelDto {
  /// Creates the duel.
  const GroupDuelLastDuelDto({
    required this.opponentId,
    required this.outcome,
    required this.ownPoints,
    required this.opponentPoints,
    this.opponentName,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory GroupDuelLastDuelDto.fromJson(Map<String, Object?> json) =>
      GroupDuelLastDuelDto(
        opponentId: (json['opponent_id'] as String?) ?? '',
        opponentName: json['opponent_name'] as String?,
        outcome: (json['outcome'] as String?) ?? outcomeDraw,
        ownPoints: (json['own_points'] as int?) ?? 0,
        opponentPoints: (json['opponent_points'] as int?) ?? 0,
      );

  /// The token of a duel the member won.
  static const String outcomeWin = 'win';

  /// The token of a level duel.
  static const String outcomeDraw = 'draw';

  /// The token of a duel the member lost.
  static const String outcomeLoss = 'loss';

  /// The member who was faced.
  final String opponentId;

  /// The opponent's display name; null when the opponent has none or has
  /// left the group.
  final String? opponentName;

  /// How the duel ended for the member: one of [outcomeWin], [outcomeDraw]
  /// or [outcomeLoss].
  final String outcome;

  /// The member's points that day.
  final int ownPoints;

  /// The opponent's points that day.
  final int opponentPoints;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => <String, Object?>{
    'opponent_id': opponentId,
    if (opponentName != null) 'opponent_name': opponentName,
    'outcome': outcome,
    'own_points': ownPoints,
    'opponent_points': opponentPoints,
  };
}

/// One member's line in the standings of a cycle, with the member's name.
final class GroupDuelStandingRowDto {
  /// Creates the line.
  const GroupDuelStandingRowDto({
    required this.userId,
    required this.rank,
    required this.played,
    required this.wins,
    required this.draws,
    required this.losses,
    required this.pointsFor,
    required this.leaguePoints,
    this.name,
    this.lastDuel,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory GroupDuelStandingRowDto.fromJson(Map<String, Object?> json) =>
      GroupDuelStandingRowDto(
        userId: (json['user_id'] as String?) ?? '',
        name: json['name'] as String?,
        rank: (json['rank'] as int?) ?? 0,
        played: (json['played'] as int?) ?? 0,
        wins: (json['wins'] as int?) ?? 0,
        draws: (json['draws'] as int?) ?? 0,
        losses: (json['losses'] as int?) ?? 0,
        pointsFor: (json['points_for'] as int?) ?? 0,
        leaguePoints: (json['league_points'] as int?) ?? 0,
        lastDuel: switch (json['last_duel']) {
          final Map<String, Object?> duel => GroupDuelLastDuelDto.fromJson(
            duel,
          ),
          _ => null,
        },
      );

  /// The member.
  final String userId;

  /// The member's display name; null when the member has none or has left
  /// the group.
  final String? name;

  /// The 1-based place; members level on every ordering key share a place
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

  /// The member's latest settled duel of the cycle; null while the member
  /// has played none.
  final GroupDuelLastDuelDto? lastDuel;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => <String, Object?>{
    'user_id': userId,
    if (name != null) 'name': name,
    'rank': rank,
    'played': played,
    'wins': wins,
    'draws': draws,
    'losses': losses,
    'points_for': pointsFor,
    'league_points': leaguePoints,
    if (lastDuel case final GroupDuelLastDuelDto last)
      'last_duel': last.toJson(),
  };
}

/// `GET /groups/{id}/duels-standings`: the standings of one cycle of a
/// `duels` group, counted by the server from the stored results.
final class GroupDuelStandingsDto {
  /// Creates the standings.
  const GroupDuelStandingsDto({
    required this.cycleNo,
    required this.startsOn,
    required this.daysInCycle,
    required this.settledDays,
    required this.isComplete,
    required this.rows,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory GroupDuelStandingsDto.fromJson(Map<String, Object?> json) =>
      GroupDuelStandingsDto(
        schemaVersion: (json['schema_version'] as int?) ?? 1,
        cycleNo: (json['cycle_no'] as int?) ?? 0,
        startsOn: (json['starts_on'] as String?) ?? '',
        daysInCycle: (json['days_in_cycle'] as int?) ?? 0,
        settledDays: (json['settled_days'] as int?) ?? 0,
        isComplete: (json['is_complete'] as bool?) ?? false,
        rows: <GroupDuelStandingRowDto>[
          for (final Object? r in (json['rows'] as List<Object?>?) ?? [])
            if (r is Map<String, Object?>) GroupDuelStandingRowDto.fromJson(r),
        ],
      );

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The 1-based number of the cycle.
  final int cycleNo;

  /// The first Riyadh day of the cycle, `YYYY-MM-DD`.
  final String startsOn;

  /// How many settled days the cycle lasts: everyone meets everyone once.
  final int daysInCycle;

  /// How many days of the cycle are settled so far.
  final int settledDays;

  /// Whether every day of the cycle is settled, so the standings are final.
  final bool isComplete;

  /// One line per member of the cycle's roster, best first.
  final List<GroupDuelStandingRowDto> rows;

  /// The schema version the server wrote.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => <String, Object?>{
    'schema_version': schemaVersion,
    'cycle_no': cycleNo,
    'starts_on': startsOn,
    'days_in_cycle': daysInCycle,
    'settled_days': settledDays,
    'is_complete': isComplete,
    'rows': <Object?>[for (final GroupDuelStandingRowDto r in rows) r.toJson()],
  };
}
