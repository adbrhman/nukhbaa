/// The owners' page of the weekly contest (script 417): `GET /owner/weeks`,
/// `GET /owner/weeks/{week}`, the body of `POST /owner/weeks/{week}/crown`
/// and the page every change answers with.
///
/// A week is named by its Monday, `YYYY-MM-DD`. Crowning is the month's: a
/// crowned week is final, so no answer here carries a replacement. Names,
/// points and pictures only: nobody's prediction crosses this wire.
library;

// NK417b_01
/// One crowning of a week as the owners read it.
final class OwnerWeekChampionDto {
  /// Creates the row.
  const OwnerWeekChampionDto({
    required this.userId,
    required this.displayName,
    required this.points,
    required this.exactCount,
    required this.decidedCount,
    required this.source,
    required this.crownedAt,
    required this.crownedBy,
    this.reason,
    this.supersededAt,
    this.photoUrl,
    this.avatarUrl,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory OwnerWeekChampionDto.fromJson(Map<String, Object?> json) =>
      OwnerWeekChampionDto(
        userId: (json['user_id'] as String?) ?? '',
        displayName: (json['display_name'] as String?) ?? '',
        points: (json['points'] as int?) ?? 0,
        exactCount: (json['exact_count'] as int?) ?? 0,
        decidedCount: (json['decided_count'] as int?) ?? 0,
        source: (json['source'] as String?) ?? '',
        crownedAt: (json['crowned_at'] as String?) ?? '',
        crownedBy: (json['crowned_by'] as String?) ?? '',
        reason: json['reason'] as String?,
        supersededAt: json['superseded_at'] as String?,
        photoUrl: json['photo_url'] as String?,
        avatarUrl: json['avatar_url'] as String?,
      );

  /// The champion.
  final String userId;

  /// The champion's display name.
  final String displayName;

  /// The week's prediction points on the final board.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Decided fixtures (the accuracy's denominator).
  final int decidedCount;

  /// Who crowned: `auto` (the server) or `owner`.
  final String source;

  /// When the week was crowned (ISO-8601 UTC).
  final String crownedAt;

  /// The account that crowned (the owner's seat, also for `auto`).
  final String crownedBy;

  /// The owner's reason, or null for the server's crowning.
  final String? reason;

  /// When this crowning was superseded (ISO-8601 UTC), or null while it
  /// stands.
  final String? supersededAt;

  /// The celebration picture (server-relative), or null without one.
  final String? photoUrl;

  /// The champion's own profile picture (server-relative), or null.
  final String? avatarUrl;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'user_id': userId,
    'display_name': displayName,
    'points': points,
    'exact_count': exactCount,
    'decided_count': decidedCount,
    'source': source,
    'crowned_at': crownedAt,
    'crowned_by': crownedBy,
    if (reason != null) 'reason': reason,
    if (supersededAt != null) 'superseded_at': supersededAt,
    if (photoUrl != null) 'photo_url': photoUrl,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
  };
}

/// One standing place of a week's podium: the second or the third.
final class OwnerWeekPodiumDto {
  /// Creates the row.
  const OwnerWeekPodiumDto({
    required this.place,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.exactCount,
    required this.decidedCount,
    this.photoUrl,
    this.avatarUrl,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory OwnerWeekPodiumDto.fromJson(Map<String, Object?> json) =>
      OwnerWeekPodiumDto(
        place: (json['place'] as int?) ?? 0,
        userId: (json['user_id'] as String?) ?? '',
        displayName: (json['display_name'] as String?) ?? '',
        points: (json['points'] as int?) ?? 0,
        exactCount: (json['exact_count'] as int?) ?? 0,
        decidedCount: (json['decided_count'] as int?) ?? 0,
        photoUrl: json['photo_url'] as String?,
        avatarUrl: json['avatar_url'] as String?,
      );

  /// 2 or 3.
  final int place;

  /// The player.
  final String userId;

  /// The player's display name.
  final String displayName;

  /// The week's prediction points on the final board.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Decided fixtures (the accuracy's denominator).
  final int decidedCount;

  /// The celebration picture (server-relative), or null without one.
  final String? photoUrl;

  /// The player's own profile picture (server-relative), or null.
  final String? avatarUrl;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'place': place,
    'user_id': userId,
    'display_name': displayName,
    'points': points,
    'exact_count': exactCount,
    'decided_count': decidedCount,
    if (photoUrl != null) 'photo_url': photoUrl,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
  };
}

/// One line of a week's board, as the owner reads it before he crowns.
final class OwnerWeekBoardLineDto {
  /// Creates the line.
  const OwnerWeekBoardLineDto({
    required this.rank,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.exactCount,
    required this.outcomeCount,
    required this.decidedCount,
    required this.fixturesScored,
    required this.priorPoints,
    this.avatarUrl,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory OwnerWeekBoardLineDto.fromJson(Map<String, Object?> json) =>
      OwnerWeekBoardLineDto(
        rank: (json['rank'] as int?) ?? 0,
        userId: (json['user_id'] as String?) ?? '',
        displayName: (json['display_name'] as String?) ?? '',
        points: (json['points'] as int?) ?? 0,
        exactCount: (json['exact_count'] as int?) ?? 0,
        outcomeCount: (json['outcome_count'] as int?) ?? 0,
        decidedCount: (json['decided_count'] as int?) ?? 0,
        fixturesScored: (json['fixtures_scored'] as int?) ?? 0,
        priorPoints: (json['prior_points'] as int?) ?? 0,
        avatarUrl: json['avatar_url'] as String?,
      );

  /// The place on the board, from 1; level players share one.
  final int rank;

  /// The player.
  final String userId;

  /// The player's display name.
  final String displayName;

  /// The week's prediction points.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Right outcomes without the exact scoreline.
  final int outcomeCount;

  /// Decided fixtures (the accuracy's denominator).
  final int decidedCount;

  /// Fixtures of the week the player was scored on.
  final int fixturesScored;

  /// The points the player held before the week (the last tie-break).
  final int priorPoints;

  /// The player's profile picture (server-relative), or null.
  final String? avatarUrl;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'rank': rank,
    'user_id': userId,
    'display_name': displayName,
    'points': points,
    'exact_count': exactCount,
    'outcome_count': outcomeCount,
    'decided_count': decidedCount,
    'fixtures_scored': fixturesScored,
    'prior_points': priorPoints,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
  };
}

/// Where a week stands for its crowning.
final class OwnerWeekStateDto {
  /// Creates the state.
  const OwnerWeekStateDto({
    required this.fixtures,
    required this.waiting,
    required this.skipped,
    required this.rescore,
    this.waitingNames,
    this.skippedNames,
    this.lastResultAt,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory OwnerWeekStateDto.fromJson(Map<String, Object?> json) =>
      OwnerWeekStateDto(
        fixtures: (json['fixtures'] as int?) ?? 0,
        waiting: (json['waiting'] as int?) ?? 0,
        skipped: (json['skipped'] as int?) ?? 0,
        rescore: (json['rescore'] as int?) ?? 0,
        waitingNames: json['waiting_names'] as String?,
        skippedNames: json['skipped_names'] as String?,
        lastResultAt: json['last_result_at'] as String?,
      );

  /// How many fixtures the week holds.
  final int fixtures;

  /// Matches without a result that may still be played.
  final int waiting;

  /// Matches without a result that do not count: postponed or cancelled.
  final int skipped;

  /// Results whose points are not all in yet.
  final int rescore;

  /// The waiting matches' names, by kickoff, or null.
  final String? waitingNames;

  /// The skipped matches' names, by kickoff, or null.
  final String? skippedNames;

  /// The latest write of any of the week's results (ISO-8601 UTC), or null.
  final String? lastResultAt;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'fixtures': fixtures,
    'waiting': waiting,
    'skipped': skipped,
    'rescore': rescore,
    if (waitingNames != null) 'waiting_names': waitingNames,
    if (skippedNames != null) 'skipped_names': skippedNames,
    if (lastResultAt != null) 'last_result_at': lastResultAt,
  };
}

/// One week in the owners' list.
final class OwnerWeekSummaryDto {
  /// Creates the line.
  const OwnerWeekSummaryDto({
    required this.week,
    required this.startsAt,
    required this.endsAt,
    required this.isOver,
    required this.podium,
    this.champion,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory OwnerWeekSummaryDto.fromJson(Map<String, Object?> json) =>
      OwnerWeekSummaryDto(
        week: (json['week'] as String?) ?? '',
        startsAt: (json['starts_at'] as String?) ?? '',
        endsAt: (json['ends_at'] as String?) ?? '',
        isOver: (json['is_over'] as bool?) ?? false,
        champion: json['champion'] is Map<String, Object?>
            ? OwnerWeekChampionDto.fromJson(
                json['champion']! as Map<String, Object?>,
              )
            : null,
        podium: [
          for (final Object? p in (json['podium'] as List<Object?>?) ?? [])
            if (p is Map<String, Object?>) OwnerWeekPodiumDto.fromJson(p),
        ],
      );

  /// The week's Monday (`YYYY-MM-DD`).
  final String week;

  /// When the week opens (ISO-8601 UTC).
  final String startsAt;

  /// When the week closes (ISO-8601 UTC).
  final String endsAt;

  /// Whether the week has closed.
  final bool isOver;

  /// The standing champion, or null while the week has none.
  final OwnerWeekChampionDto? champion;

  /// The standing second and third places.
  final List<OwnerWeekPodiumDto> podium;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'week': week,
    'starts_at': startsAt,
    'ends_at': endsAt,
    'is_over': isOver,
    if (champion != null) 'champion': champion!.toJson(),
    'podium': [for (final OwnerWeekPodiumDto p in podium) p.toJson()],
  };
}

/// `GET /owner/weeks`: the latest weeks, the current one first.
final class OwnerWeeksDto {
  /// Creates the list.
  const OwnerWeeksDto({
    required this.weeks,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory OwnerWeeksDto.fromJson(Map<String, Object?> json) => OwnerWeeksDto(
    schemaVersion: (json['schema_version'] as int?) ?? 1,
    weeks: [
      for (final Object? w in (json['weeks'] as List<Object?>?) ?? [])
        if (w is Map<String, Object?>) OwnerWeekSummaryDto.fromJson(w),
    ],
  );

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The weeks, the current one first.
  final List<OwnerWeekSummaryDto> weeks;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'weeks': [for (final OwnerWeekSummaryDto w in weeks) w.toJson()],
  };
}

/// `GET /owner/weeks/{week}`, and the answer of the crowning and of the
/// picture: one week as the owner reads it.
final class OwnerWeekDetailDto {
  /// Creates the page.
  const OwnerWeekDetailDto({
    required this.week,
    required this.startsAt,
    required this.endsAt,
    required this.isOver,
    required this.state,
    required this.history,
    required this.podium,
    required this.board,
    required this.leaderCount,
    this.champion,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory OwnerWeekDetailDto.fromJson(Map<String, Object?> json) =>
      OwnerWeekDetailDto(
        schemaVersion: (json['schema_version'] as int?) ?? 1,
        week: (json['week'] as String?) ?? '',
        startsAt: (json['starts_at'] as String?) ?? '',
        endsAt: (json['ends_at'] as String?) ?? '',
        isOver: (json['is_over'] as bool?) ?? false,
        state: json['state'] is Map<String, Object?>
            ? OwnerWeekStateDto.fromJson(json['state']! as Map<String, Object?>)
            : const OwnerWeekStateDto(
                fixtures: 0,
                waiting: 0,
                skipped: 0,
                rescore: 0,
              ),
        champion: json['champion'] is Map<String, Object?>
            ? OwnerWeekChampionDto.fromJson(
                json['champion']! as Map<String, Object?>,
              )
            : null,
        history: [
          for (final Object? h in (json['history'] as List<Object?>?) ?? [])
            if (h is Map<String, Object?>) OwnerWeekChampionDto.fromJson(h),
        ],
        podium: [
          for (final Object? p in (json['podium'] as List<Object?>?) ?? [])
            if (p is Map<String, Object?>) OwnerWeekPodiumDto.fromJson(p),
        ],
        board: [
          for (final Object? b in (json['board'] as List<Object?>?) ?? [])
            if (b is Map<String, Object?>) OwnerWeekBoardLineDto.fromJson(b),
        ],
        leaderCount: (json['leader_count'] as int?) ?? 0,
      );

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The week's Monday (`YYYY-MM-DD`).
  final String week;

  /// When the week opens (ISO-8601 UTC).
  final String startsAt;

  /// When the week closes (ISO-8601 UTC).
  final String endsAt;

  /// Whether the week has closed.
  final bool isOver;

  /// Where the week stands: matches still to come, postponed ones, points
  /// not all in.
  final OwnerWeekStateDto state;

  /// The standing champion, or null while the week has none.
  final OwnerWeekChampionDto? champion;

  /// Every crowning of the week, oldest first.
  final List<OwnerWeekChampionDto> history;

  /// The standing second and third places.
  final List<OwnerWeekPodiumDto> podium;

  /// The top of the week's board, never cutting a tie for first place.
  final List<OwnerWeekBoardLineDto> board;

  /// How many of the first [board] lines are level for the crown: the only
  /// players an owner may crown.
  final int leaderCount;

  /// The schema version of this payload.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'week': week,
    'starts_at': startsAt,
    'ends_at': endsAt,
    'is_over': isOver,
    'state': state.toJson(),
    if (champion != null) 'champion': champion!.toJson(),
    'history': [for (final OwnerWeekChampionDto h in history) h.toJson()],
    'podium': [for (final OwnerWeekPodiumDto p in podium) p.toJson()],
    'board': [for (final OwnerWeekBoardLineDto b in board) b.toJson()],
    'leader_count': leaderCount,
  };
}

/// The body of `POST /owner/weeks/{week}/crown`: the player to crown and why.
final class OwnerWeekCrownDto {
  /// Creates the body.
  const OwnerWeekCrownDto({required this.userId, this.reason});

  /// The chosen player, or null when the field is missing or not a string --
  /// the use-case then refuses it rather than guessing.
  static String? userIdOf(Map<String, Object?> json) {
    final Object? raw = json['user_id'];
    return raw is String ? raw : null;
  }

  /// The owner's reason, or null when the field is missing or not a string.
  static String? reasonOf(Map<String, Object?> json) {
    final Object? raw = json['reason'];
    return raw is String ? raw : null;
  }

  /// The player to crown.
  final String userId;

  /// Why: mandatory, 1 to 500 characters (the use-case refuses otherwise).
  final String? reason;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'user_id': userId,
    if (reason != null) 'reason': reason,
  };
}
