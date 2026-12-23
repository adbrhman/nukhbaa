import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres-backed [OwnerPhoneReader] over the same two sources as the
/// shared-phones list: `identity.install_accounts` (0197) and
/// `notification.device_token_owners` (0177), for the primary seat of
/// `admin.platform_owners` (0217).
///
/// Total: never throws; a malformed id is a transient
/// `identity.row_corrupt`.
final class PostgresOwnerPhoneReader implements OwnerPhoneReader {
  /// Creates the reader over an open [PostgresConnection].
  const PostgresOwnerPhoneReader(this._connection);

  final PostgresConnection _connection;

  static const String _sql = '''
WITH sightings AS (
  SELECT 'i:' || install_key AS device_key, user_id
  FROM identity.install_accounts
  UNION ALL
  SELECT 't:' || token_key, user_id
  FROM notification.device_token_owners
),
primary_owner AS (
  SELECT user_id FROM admin.platform_owners WHERE seat = 'primary'
)
SELECT DISTINCT s.user_id::text AS id
FROM sightings s
WHERE s.device_key IN (
  SELECT o.device_key
  FROM sightings o
  JOIN primary_owner p ON p.user_id = o.user_id
)
  AND s.user_id NOT IN (SELECT user_id FROM primary_owner)
''';

  @override
  Future<Result<Set<UserId>>> accountsOnOwnerPhones() async {
    final result = await _connection.query(_sql);
    switch (result) {
      case Err<List<Map<String, dynamic>>>(:final error):
        return Result.err(error);
      case Ok<List<Map<String, dynamic>>>(:final value):
        final ids = <UserId>{};
        for (final row in value) {
          final parsed = UserId.tryParse(row['id']?.toString());
          if (parsed is Err<UserId>) {
            return const Result.err(
              AppError.transient(
                'identity.row_corrupt',
                'An owner-phone row has an invalid id',
              ),
            );
          }
          ids.add((parsed as Ok<UserId>).value);
        }
        return Result.ok(ids);
    }
  }
}
