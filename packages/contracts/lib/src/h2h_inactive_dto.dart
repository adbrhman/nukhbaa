/// Wire shapes of the group of the absent and the registered who never
/// predicted (NK388, decided by the owner on 2026-11-30):
/// `GET /admin/h2h/inactive`.
library;

/// One player of the group.
final class H2hInactivePlayerDto {
  /// Creates a row.
  const H2hInactivePlayerDto({
    required this.userId,
    required this.displayName,
    required this.kind,
    required this.days,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory H2hInactivePlayerDto.fromJson(Map<String, Object?> json) =>
      H2hInactivePlayerDto(
        userId: (json['user_id'] as String?) ?? '',
        displayName: json['display_name'] as String?,
        kind: (json['kind'] as String?) ?? '',
        days: (json['days'] as int?) ?? 0,
      );

  /// The player (UUID string).
  final String userId;

  /// His name, or null when he has none.
  final String? displayName;

  /// `absent` (left his seat for absence) or `never_predicted` (registered
  /// a week ago or more, no prediction at all).
  final String kind;

  /// Whole days since his last prediction (`absent`), or since he
  /// registered (`never_predicted`).
  final int days;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'user_id': userId,
    'display_name': displayName,
    'kind': kind,
    'days': days,
  };
}

/// The whole group: the absent first, each kind the longest first.
final class H2hInactiveListDto {
  /// Creates the list.
  const H2hInactiveListDto({required this.players});

  /// Deserializes from a JSON map, tolerating missing keys.
  factory H2hInactiveListDto.fromJson(Map<String, Object?> json) =>
      H2hInactiveListDto(
        players: [
          for (final e in (json['players'] as List<Object?>?) ?? const [])
            if (e is Map<Object?, Object?>)
              H2hInactivePlayerDto.fromJson(e.cast<String, Object?>()),
        ],
      );

  /// Its players.
  final List<H2hInactivePlayerDto> players;

  /// The players who left their seat for absence.
  int get absentCount => players.where((p) => p.kind == 'absent').length;

  /// The players registered a week ago or more who never predicted.
  int get neverPredictedCount =>
      players.where((p) => p.kind == 'never_predicted').length;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'players': [for (final p in players) p.toJson()],
  };
}
