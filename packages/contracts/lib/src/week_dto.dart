/// The weekly contest as the players read it (script 418): the champions of
/// the weeks with their podium (`GET /weeks`) and a week's board
/// (`GET /weeks/{week}`).
///
/// A week is named by its Monday, `YYYY-MM-DD`. Names, points and pictures
/// only: nobody's prediction crosses this wire, and the tie-break figures the
/// owners read stay on their own page.
library;

// NK418b_01
/// One crowned champion of a week, as `GET /weeks` lists them.
final class WeekChampionDto {
  /// Creates the row.
  const WeekChampionDto({
    required this.week,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.exactCount,
    required this.decidedCount,
    required this.crownedAt,
    required this.celebrateUntil,
    this.photoUrl,
    this.avatarUrl,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory WeekChampionDto.fromJson(Map<String, Object?> json) =>
      WeekChampionDto(
        week: (json['week'] as String?) ?? '',
        userId: (json['user_id'] as String?) ?? '',
        displayName: (json['display_name'] as String?) ?? '',
        points: (json['points'] as int?) ?? 0,
        exactCount: (json['exact_count'] as int?) ?? 0,
        decidedCount: (json['decided_count'] as int?) ?? 0,
        crownedAt: (json['crowned_at'] as String?) ?? '',
        celebrateUntil: (json['celebrate_until'] as String?) ?? '',
        photoUrl: json['photo_url'] as String?,
        avatarUrl: json['avatar_url'] as String?,
      );

  /// The week's Monday (`YYYY-MM-DD`).
  final String week;

  /// The champion.
  final String userId;

  /// The champion's display name.
  final String displayName;

  /// The week's points, frozen at the crowning.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Decided fixtures, the accuracy's denominator.
  final int decidedCount;

  /// When the week was crowned (ISO-8601 UTC).
  final String crownedAt;

  /// When the celebration ends (ISO-8601 UTC): a day from the week's end.
  final String celebrateUntil;

  /// Server-relative URL of the celebration picture, when there is one.
  final String? photoUrl;

  /// Server-relative URL of the champion's own avatar, when there is one.
  final String? avatarUrl;

  /// The exact scorelines over the decided fixtures, rounded to a percent;
  /// null when nothing was decided.
  int? get accuracyPercent =>
      decidedCount <= 0 ? null : (exactCount * 100 / decidedCount).round();

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'week': week,
    'user_id': userId,
    'display_name': displayName,
    'points': points,
    'exact_count': exactCount,
    'decided_count': decidedCount,
    'crowned_at': crownedAt,
    'celebrate_until': celebrateUntil,
    if (photoUrl != null) 'photo_url': photoUrl,
    if (avatarUrl != null) 'avatar_url': avatarUrl,
  };
}

/// One podium place (second or third) of a week.
final class WeekPodiumDto {
  /// Creates the row.
  const WeekPodiumDto({
    required this.week,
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
  factory WeekPodiumDto.fromJson(Map<String, Object?> json) => WeekPodiumDto(
    week: (json['week'] as String?) ?? '',
    place: (json['place'] as int?) ?? 0,
    userId: (json['user_id'] as String?) ?? '',
    displayName: (json['display_name'] as String?) ?? '',
    points: (json['points'] as int?) ?? 0,
    exactCount: (json['exact_count'] as int?) ?? 0,
    decidedCount: (json['decided_count'] as int?) ?? 0,
    photoUrl: json['photo_url'] as String?,
    avatarUrl: json['avatar_url'] as String?,
  );

  /// The week's Monday (`YYYY-MM-DD`).
  final String week;

  /// The place: 2 or 3.
  final int place;

  /// The player.
  final String userId;

  /// The player's display name.
  final String displayName;

  /// The week's points.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Decided fixtures.
  final int decidedCount;

  /// Server-relative URL of the celebration picture, when there is one.
  final String? photoUrl;

  /// Server-relative URL of the player's own avatar, when there is one.
  final String? avatarUrl;

  /// The exact scorelines over the decided fixtures, rounded to a percent;
  /// null when nothing was decided.
  int? get accuracyPercent =>
      decidedCount <= 0 ? null : (exactCount * 100 / decidedCount).round();

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'week': week,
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

/// `GET /weeks`: every crowned week, newest first, with the podium beside it.
final class WeekChampionsDto {
  /// Creates the list.
  const WeekChampionsDto({
    required this.champions,
    this.podium = const <WeekPodiumDto>[],
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory WeekChampionsDto.fromJson(Map<String, Object?> json) =>
      WeekChampionsDto(
        schemaVersion: (json['schema_version'] as int?) ?? 1,
        champions: [
          for (final Object? c in (json['champions'] as List<Object?>?) ?? [])
            if (c is Map<String, Object?>) WeekChampionDto.fromJson(c),
        ],
        podium: [
          for (final Object? p in (json['podium'] as List<Object?>?) ?? [])
            if (p is Map<String, Object?>) WeekPodiumDto.fromJson(p),
        ],
      );

  /// The current schema version for this DTO.
  static const int currentSchemaVersion = 1;

  /// The standing champions, newest week first.
  final List<WeekChampionDto> champions;

  /// The podium places of those weeks.
  final List<WeekPodiumDto> podium;

  /// The schema version the server wrote.
  final int schemaVersion;

  /// The podium places of [week], second place first.
  List<WeekPodiumDto> podiumOf(String week) => [
    for (final WeekPodiumDto p in podium)
      if (p.week == week) p,
  ]..sort((a, b) => a.place.compareTo(b.place));

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'champions': [for (final WeekChampionDto c in champions) c.toJson()],
    'podium': [for (final WeekPodiumDto p in podium) p.toJson()],
  };
}

/// One line of a week's board.
final class WeekBoardEntryDto {
  /// Creates the line.
  const WeekBoardEntryDto({
    required this.rank,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.exactCount,
    required this.outcomeCount,
    required this.decidedCount,
    required this.fixturesScored,
    this.avatarUrl,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory WeekBoardEntryDto.fromJson(Map<String, Object?> json) =>
      WeekBoardEntryDto(
        rank: (json['rank'] as int?) ?? 0,
        userId: (json['user_id'] as String?) ?? '',
        displayName: (json['display_name'] as String?) ?? '',
        points: (json['points'] as int?) ?? 0,
        exactCount: (json['exact_count'] as int?) ?? 0,
        outcomeCount: (json['outcome_count'] as int?) ?? 0,
        decidedCount: (json['decided_count'] as int?) ?? 0,
        fixturesScored: (json['fixtures_scored'] as int?) ?? 0,
        avatarUrl: json['avatar_url'] as String?,
      );

  /// The place; players level on every tie-break share one.
  final int rank;

  /// The player.
  final String userId;

  /// The player's display name.
  final String displayName;

  /// The week's points.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Right outcomes that were not exact.
  final int outcomeCount;

  /// Decided fixtures.
  final int decidedCount;

  /// Fixtures of the week scored for this player.
  final int fixturesScored;

  /// Server-relative URL of the player's own avatar, when there is one.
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
    if (avatarUrl != null) 'avatar_url': avatarUrl,
  };
}

/// `GET /weeks/{week}`: one week's board, live and partial like the month's.
final class WeekBoardDto {
  /// Creates the board.
  const WeekBoardDto({
    required this.week,
    required this.startsAt,
    required this.endsAt,
    required this.isOver,
    required this.entries,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory WeekBoardDto.fromJson(Map<String, Object?> json) => WeekBoardDto(
    schemaVersion: (json['schema_version'] as int?) ?? 1,
    week: (json['week'] as String?) ?? '',
    startsAt: (json['starts_at'] as String?) ?? '',
    endsAt: (json['ends_at'] as String?) ?? '',
    isOver: (json['is_over'] as bool?) ?? false,
    entries: [
      for (final Object? e in (json['entries'] as List<Object?>?) ?? [])
        if (e is Map<String, Object?>) WeekBoardEntryDto.fromJson(e),
    ],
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

  /// The board, first place first.
  final List<WeekBoardEntryDto> entries;

  /// The schema version the server wrote.
  final int schemaVersion;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'schema_version': schemaVersion,
    'week': week,
    'starts_at': startsAt,
    'ends_at': endsAt,
    'is_over': isOver,
    'entries': [for (final WeekBoardEntryDto e in entries) e.toJson()],
  };
}
