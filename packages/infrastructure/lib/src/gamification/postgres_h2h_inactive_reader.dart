import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for [H2hInactiveReader] (NK388): the group of the
/// absent and the registered who never predicted, read on demand from the
/// seats left for absence (0214), the late seats (0229) and the accounts.
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2).
final class PostgresH2hInactiveReader implements H2hInactiveReader {
  /// Creates the reader over an open [PostgresConnection].
  const PostgresH2hInactiveReader(this._connection);

  final PostgresConnection _connection;

  /// The absent: a player of the latest drawn month who left his seat for
  /// absence and took no seat after it (a late seat, a fill, a waiting
  /// seat), with the whole days since his last prediction. Then the
  /// accounts registered seven days or more before `@now` with no
  /// prediction at all, with the whole days since they registered. Neither
  /// suspended nor hidden; each kind the longest first.
  static const String inactiveSql = '''
WITH month AS (
  SELECT max(mo.month_start) AS month_start
  FROM gamification.h2h_months mo
  WHERE NOT mo.is_pilot
),
absent AS (
  SELECT v.out_user AS user_id, max(v.created_at) AS left_at
  FROM gamification.h2h_seat_vacancies v
  JOIN month m ON m.month_start = v.month_start
  WHERE NOT EXISTS (
      SELECT 1 FROM gamification.h2h_late_seats ls
      WHERE ls.month_start = v.month_start
        AND ls.user_id = v.out_user
        AND ls.created_at > v.created_at
    )
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_vacancy_fills f
      WHERE f.month_start = v.month_start
        AND f.in_user = v.out_user
        AND f.created_at > v.created_at
    )
    AND NOT EXISTS (
      SELECT 1 FROM gamification.h2h_waiting_seats ws
      WHERE ws.month_start = v.month_start
        AND ws.user_id = v.out_user
        AND ws.created_at > v.created_at
    )
  GROUP BY v.out_user
)
SELECT u.id::text AS user_id,
       u.display_name AS display_name,
       'absent' AS kind,
       floor(extract(epoch FROM (
         @now::timestamptz - COALESCE(
           (SELECT max(fp.submitted_at)
              FROM competition.participants p
              JOIN prediction.fixture_predictions fp
                ON fp.participant_id = p.id
             WHERE p.user_id = a.user_id),
           a.left_at)
       )) / 86400)::integer AS days
FROM absent a
JOIN identity.users u
  ON u.id = a.user_id AND u.status <> 'suspended' AND u.hidden_at IS NULL
UNION ALL
SELECT u.id::text,
       u.display_name,
       'never_predicted',
       floor(extract(epoch FROM (@now::timestamptz - u.created_at))
             / 86400)::integer
FROM identity.users u
WHERE u.status <> 'suspended'
  AND u.hidden_at IS NULL
  AND u.created_at <= @now::timestamptz - interval '7 days'
  AND NOT EXISTS (
    SELECT 1
    FROM competition.participants p
    JOIN prediction.fixture_predictions fp ON fp.participant_id = p.id
    WHERE p.user_id = u.id
  )
ORDER BY kind, days DESC, user_id
''';

  @override
  Future<Result<List<H2hInactivePlayer>>> inactiveAt(DateTime now) async {
    final result = await _connection.query(
      inactiveSql,
      parameters: {'now': now.toUtc().toIso8601String()},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final players = <H2hInactivePlayer>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final kind = switch (row['kind']) {
        'absent' => H2hInactiveKind.absent,
        'never_predicted' => H2hInactiveKind.neverPredicted,
        _ => null,
      };
      final days = _int(row['days']);
      if (user is Err<UserId> || kind == null || days == null) {
        return const Result.err(
          AppError.transient(
            'gamification.h2h_row_corrupt',
            'A stored head-to-head inactive row could not be read',
          ),
        );
      }
      players.add(
        H2hInactivePlayer(
          userId: (user as Ok<UserId>).value,
          displayName: row['display_name'] as String?,
          kind: kind,
          days: days,
        ),
      );
    }
    return Result.ok(List<H2hInactivePlayer>.unmodifiable(players));
  }

  static int? _int(Object? raw) {
    if (raw is int) {
      return raw;
    }
    if (raw is BigInt && raw.isValidInt) {
      return raw.toInt();
    }
    if (raw is String) {
      return int.tryParse(raw);
    }
    return null;
  }
}
