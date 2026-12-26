import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres-backed [BadgeProgressReader] over `gamification.events`
/// (migration 0053, P2-6).
///
/// One read-only statement: the stream grouped by player, with each count a
/// `FILTER` over the event type. The index `events_user_type_occurred_idx`
/// exists for exactly this read. Nothing here writes, updates or deletes.
///
/// The weekly league was retired on 2026-10-18 (script 113): its events are
/// neither counted nor scanned, and the `WHERE` keeps the read to the four
/// event types the active catalog needs.
///
/// The head-to-head counts read `h2h_league_finished` the same way: the
/// outcome, the first division and a first place on more than zero league
/// points (the four badges that replaced the weekly ones on 2026-10-18).
///
/// The event types, the outcome and the top tier are written as literals, and
/// the adapter's test pins each one to the domain constant it mirrors, so a
/// renamed wire value cannot silently make a badge unearnable.
///
/// A first place counts only on more than zero points; the guard is a `CASE`
/// so the cast to a number is never evaluated on a payload that is not one.
///
/// Total (Application ADR, Section 2): never throws.
final class PostgresBadgeProgressReader implements BadgeProgressReader {
  /// Creates the reader over an open [PostgresConnection].
  const PostgresBadgeProgressReader(this._connection);

  final PostgresConnection _connection;

  /// NKtg09d: whether a judged month was finished in the elite groups: the
  /// first division, and from January 2027 groups 10 to 16 as well, which
  /// are stored in division 2. Reads the event as `e`, its group as `l`.
  static const String eliteMonthSql = '''
(e.payload->>'division' = '1'
 OR (e.payload->>'month' >= '2027-01-01'
     AND e.payload->>'division' = '2'
     AND l.group_index < ${H2hSeasonPlan.firstLowerIndex}))''';

  static const String _readAllSql =
      '''
SELECT e.user_id::text AS user_id,
       (count(*) FILTER (
         WHERE e.event_type = 'prediction_placed'
       ))::int AS predictions_placed,
       (count(*) FILTER (
         WHERE e.event_type = 'daily_challenge_completed'
       ))::int AS perfect_days,
       (count(*) FILTER (
         WHERE e.event_type = 'h2h_league_finished'
       ))::int AS months_finished,
       (count(*) FILTER (
         WHERE e.event_type = 'h2h_league_finished'
           AND e.payload->>'outcome' = 'promoted'
       ))::int AS month_promotions,
       (count(*) FILTER (
         WHERE e.event_type = 'h2h_league_finished'
           AND e.payload->>'rank' = '1'
           AND CASE
                 WHEN jsonb_typeof(e.payload->'league_points') = 'number'
                   THEN (e.payload->>'league_points')::numeric > 0
                 ELSE false
               END
       ))::int AS months_won,
       (count(*) FILTER (
         WHERE e.event_type = 'h2h_league_finished'
           AND $eliteMonthSql
       ))::int AS first_division_months,
       string_agg(e.payload->>'code', ',') FILTER (
         WHERE e.event_type = 'badge_unlocked'
       ) AS unlocked_codes
FROM gamification.events e
LEFT JOIN gamification.h2h_leagues l ON l.id = e.ref_id
WHERE e.event_type IN (
  'prediction_placed',
  'daily_challenge_completed',
  'h2h_league_finished',
  'badge_unlocked'
)
GROUP BY e.user_id
ORDER BY e.user_id
''';

  @override
  Future<Result<List<UserBadgeStanding>>> readAll() async {
    final result = await _connection.query(_readAllSql);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;

    final standings = <UserBadgeStanding>[];
    for (final row in rows) {
      final idResult = UserId.tryParse(row['user_id']?.toString());
      if (idResult is Err<UserId>) {
        return Result.err(idResult.error);
      }
      standings.add(
        UserBadgeStanding(
          userId: (idResult as Ok<UserId>).value,
          progress: BadgeProgress(
            predictionsPlaced: _count(row['predictions_placed']),
            perfectDays: _count(row['perfect_days']),
            monthsFinished: _count(row['months_finished']),
            monthPromotions: _count(row['month_promotions']),
            monthsWon: _count(row['months_won']),
            firstDivisionMonths: _count(row['first_division_months']),
          ),
          unlocked: _codes(row['unlocked_codes']),
        ),
      );
    }
    return Result.ok(List<UserBadgeStanding>.unmodifiable(standings));
  }

  /// A count may arrive as an int or, under a text-codec projection, as a
  /// string. An unreadable one reads as zero: a badge is under-awarded and
  /// caught up on a later run, never granted on a number that was not read.
  static int _count(Object? raw) {
    if (raw is int) {
      return raw;
    }
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  /// The catalog badges named in the comma-joined [raw] codes. A code the
  /// catalog no longer knows is skipped.
  static Set<BadgeCode> _codes(Object? raw) {
    final codes = <BadgeCode>{};
    for (final part in (raw?.toString() ?? '').split(',')) {
      final code = BadgeCode.tryParse(part.trim());
      if (code != null) {
        codes.add(code);
      }
    }
    return codes;
  }
}
