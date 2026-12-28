/// Wire shape of `GET /admin/result-exceptions`.
library;

/// One match the results sync left for an admin.
final class ResultExceptionDto {
  /// Creates the entry.
  const ResultExceptionDto({
    required this.fixtureId,
    required this.reason,
    required this.kickoffAt,
  });

  /// Deserializes from a JSON map.
  factory ResultExceptionDto.fromJson(Map<String, Object?> json) {
    return ResultExceptionDto(
      fixtureId: json['fixture_id']! as String,
      reason: json['reason']! as String,
      kickoffAt: json['kickoff_at']! as String,
    );
  }

  /// The app's fixture id.
  final String fixtureId;

  /// `overdue`, `postponed`, `cancelled` or `correctionUnsettled`.
  final String reason;

  /// Kickoff, ISO-8601 UTC.
  final String kickoffAt;

  /// Serializes to a JSON map.
  Map<String, Object?> toJson() => {
    'fixture_id': fixtureId,
    'reason': reason,
    'kickoff_at': kickoffAt,
  };
}

/// Every such match.
final class ResultExceptionListDto {
  /// Creates the list.
  const ResultExceptionListDto({required this.items});

  /// Deserializes from a JSON map.
  factory ResultExceptionListDto.fromJson(Map<String, Object?> json) {
    return ResultExceptionListDto(
      items: [
        for (final item in json['items']! as List<Object?>)
          ResultExceptionDto.fromJson(item! as Map<String, Object?>),
      ],
    );
  }

  /// Earliest kickoff first.
  final List<ResultExceptionDto> items;

  /// Serializes to a JSON map.
  Map<String, Object?> toJson() => {
    'items': [for (final item in items) item.toJson()],
  };
}
