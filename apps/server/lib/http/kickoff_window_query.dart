import 'package:shared/shared.dart';

/// The `from` and `to` of a day's board, as UTC instants; both null when the
/// query has neither.
typedef KickoffWindowQuery = ({DateTime? from, DateTime? to});

/// Reads the optional `from` (inclusive) and `to` (exclusive) ISO-8601 query
/// parameters of a board narrowed to the matches kicking off between them.
/// Text that is no date, an empty value included, is refused
/// `leaderboard.invalid_window`. Whether the two make a sound window is the
/// use case's rule, not the route's.
///
/// The season's fixture board and a friends' group's month board (sqd07) both
/// read their window here.
Result<KickoffWindowQuery> readKickoffWindow(Map<String, String> query) {
  final DateTime? from = _utc(query['from']);
  final DateTime? to = _utc(query['to']);
  if ((query['from'] != null && from == null) ||
      (query['to'] != null && to == null)) {
    return const Result.err(
      AppError.validation('leaderboard.invalid_window', 'Invalid date window'),
    );
  }
  return Result.ok((from: from, to: to));
}

DateTime? _utc(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  return DateTime.tryParse(raw)?.toUtc();
}
