/// NK452b: wire shapes of the league points the owner adds to moved players
/// (`/owner/h2h-points`, NK451b).
library;

/// A player the owner may add points to.
final class H2hOwnerPointsPlayerDto {
  /// Creates a player.
  const H2hOwnerPointsPlayerDto({
    required this.userId,
    this.email,
    this.displayName,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory H2hOwnerPointsPlayerDto.fromJson(Map<String, Object?> json) =>
      H2hOwnerPointsPlayerDto(
        userId: (json['user_id'] as String?) ?? '',
        email: json['email'] as String?,
        displayName: json['display_name'] as String?,
      );

  /// The account (UUID string).
  final String userId;

  /// Its email, or null when the account has none.
  final String? email;

  /// Its name, or null when it has none.
  final String? displayName;
}

/// One addition of league points.
final class H2hOwnerPointsEntryDto {
  /// Creates an entry.
  const H2hOwnerPointsEntryDto({
    required this.userId,
    required this.points,
    required this.reason,
    required this.createdAt,
  });

  /// Deserializes from a JSON map, tolerating missing keys.
  factory H2hOwnerPointsEntryDto.fromJson(Map<String, Object?> json) =>
      H2hOwnerPointsEntryDto(
        userId: (json['user_id'] as String?) ?? '',
        points: (json['points'] as int?) ?? 0,
        reason: (json['reason'] as String?) ?? '',
        createdAt: (json['created_at'] as String?) ?? '',
      );

  /// Who got them.
  final String userId;

  /// League points; negative takes some back.
  final int points;

  /// Why.
  final String reason;

  /// When, ISO 8601.
  final String createdAt;
}

/// Response body of `GET /owner/h2h-points`.
final class H2hOwnerPointsDto {
  /// Creates a sheet.
  const H2hOwnerPointsDto({required this.players, required this.entries});

  /// Deserializes from a JSON map, tolerating missing keys.
  factory H2hOwnerPointsDto.fromJson(Map<String, Object?> json) =>
      H2hOwnerPointsDto(
        players: [
          for (final e in (json['players'] as List<Object?>?) ?? const [])
            if (e is Map<Object?, Object?>)
              H2hOwnerPointsPlayerDto.fromJson(e.cast<String, Object?>()),
        ],
        entries: [
          for (final e in (json['entries'] as List<Object?>?) ?? const [])
            if (e is Map<Object?, Object?>)
              H2hOwnerPointsEntryDto.fromJson(e.cast<String, Object?>()),
        ],
      );

  /// The players who moved in the month.
  final List<H2hOwnerPointsPlayerDto> players;

  /// Every addition of the month, oldest first.
  final List<H2hOwnerPointsEntryDto> entries;
}

/// Request body of `POST /owner/h2h-points`.
final class H2hOwnerPointsRequestDto {
  /// Creates a request.
  const H2hOwnerPointsRequestDto({
    required this.month,
    required this.userId,
    required this.points,
    required this.reason,
  });

  /// The month (`YYYY-MM-01`).
  final String month;

  /// Who gets the points.
  final String userId;

  /// League points; negative takes some back.
  final int points;

  /// Why.
  final String reason;

  /// Serializes to a JSON-encodable map.
  Map<String, Object?> toJson() => {
    'month': month,
    'user_id': userId,
    'points': points,
    'reason': reason,
  };
}
