import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
// `postgres` exports its own `Result`; we only need its exception hierarchy
// here (to read the SQLSTATE `code` off a `ServerException`), so hide `Result`
// to keep `Result<T>` unambiguously our `shared` union.
import 'package:postgres/postgres.dart' hide Result;
import 'package:shared/shared.dart';

/// Postgres-backed [UserAdminRepository] over the canonical `identity.users`
/// table (Database ADR §3; migration `0001_identity.sql`) — the admin
/// user-sanction surface's storage adapter (Admin Panel decision OPEN-A #1;
/// §4 Q2/Q3).
///
/// The ratified `UserDirectory` (`PostgresUserDirectory`) only knows how to
/// *ensure* the caller's own row from a verified principal; it has no
/// "find an arbitrary user by id" or "update another user's status" capability,
/// and widening that frozen port would violate the no-change-without-approval
/// rule (Roadmap ADR §rules). `SuspendUser`/`ReinstateUser` act on a TARGET
/// user (by path id), so this adapter implements the narrow [UserAdminRepository]
/// that exposes exactly those two operations, reading/writing the SAME
/// `identity.users` row the directory owns.
///
/// The adapter is *total* (Application ADR §2): it never throws. It speaks only
/// in the domain [User] aggregate and typed ids; SQL and rows never leak. A
/// driver failure is surfaced as [ErrorKind.transient]; a malformed row is
/// mapped to a transient `identity.row_corrupt` (mirroring the directory
/// adapter's own guard). All queries bind values through `@named` parameters
/// (Security ADR §2).
///
/// The sanction is a **status-only** mutation: [updateUser] writes ONLY the
/// `status` column (plus the `updated_at` maintenance the migration also backs
/// with a trigger). It never touches `role` or `email` — the admin surface has
/// no authority over those (role elevation is a separate platform decision;
/// email is provider-sourced), so a stray field can never ride in on a
/// status change.
final class PostgresUserAdminRepository implements UserAdminRepository {
  /// Creates the repository over an open [PostgresConnection].
  const PostgresUserAdminRepository(this._connection);

  final PostgresConnection _connection;

  // --------------------------------------------------------------------------
  // findUserById — resolve a target user by id, or null
  // --------------------------------------------------------------------------

  static const String _findSql = '''
SELECT id, email, role::text, status::text, display_name
FROM identity.users
WHERE id = @id
''';

  @override
  Future<Result<User?>> findUserById(UserId id) async {
    final result = await _connection.query(
      _findSql,
      parameters: {'id': id.value},
    );
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>(:final value) =>
        value.isEmpty ? const Result.ok(null) : _mapOne(value.first),
    };
  }

  // --------------------------------------------------------------------------
  // updateUser — persist a status-only transition
  // --------------------------------------------------------------------------

  // Writes ONLY the status column (the sole field the admin surface mutates);
  // role/email are untouched. `updated_at = now()` keeps the column honest (the
  // migration's trigger is the backstop). RETURNING re-reads the row so the
  // stored value — not the in-memory candidate — is what the caller observes,
  // mirroring the directory adapter's upsert-returning discipline. A WHERE that
  // matches no row (the user vanished between find and update) RETURNs nothing,
  // surfaced as a transient `identity.update_no_row` rather than a silent no-op.
  static const String _updateSql = '''
UPDATE identity.users
SET status = @status,
    updated_at = now()
WHERE id = @id
RETURNING id, email, role::text, status::text, display_name
''';

  @override
  Future<Result<User>> updateUser(User user) async {
    final result = await _connection.query(
      _updateSql,
      parameters: {'id': user.id.value, 'status': _statusToken(user.status)},
    );
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(
        _reclassify(error),
      ),
      Ok<List<Map<String, dynamic>>>(:final value) =>
        value.isEmpty
            ? const Result.err(
                AppError.transient(
                  'identity.update_no_row',
                  'Status update affected no user row',
                ),
              )
            : _mapOne(value.first),
    };
  }

  // --------------------------------------------------------------------------
  // listUsers — browse by optional display-name/email-contains search
  // --------------------------------------------------------------------------

  static const String _listSql = '''
SELECT id, email, role::text, status::text, display_name
FROM identity.users
WHERE (
  @search::text IS NULL
  OR display_name ILIKE @search
  OR email ILIKE @search
)
ORDER BY display_name ASC, email ASC
LIMIT @limit
''';

  // For an admin who may not read addresses in full (R4, decision d5): the
  // display name still matches by contains, the e-mail only as a whole
  // address, ignoring case. @exact is the raw search text, not the LIKE
  // pattern. `lower()` on both sides keeps this right whether the column is
  // text or citext.
  // NKSEC06C_02
  static const String _listExactEmailSql = '''
SELECT id, email, role::text, status::text, display_name
FROM identity.users
WHERE (
  @search::text IS NULL
  OR display_name ILIKE @search
  OR lower(email) = lower(@exact::text)
)
ORDER BY display_name ASC, email ASC
LIMIT @limit
''';

  @override
  Future<Result<List<User>>> listUsers({
    String? search,
    required bool exactEmail,
    required int limit,
  }) async {
    final pattern = search == null ? null : '%${_escapeLike(search)}%';
    final result = await _connection.query(
      exactEmail ? _listExactEmailSql : _listSql,
      parameters: exactEmail
          ? {'search': pattern, 'exact': search, 'limit': limit}
          : {'search': pattern, 'limit': limit},
    );
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>(:final value) => _mapMany(value),
    };
  }

  // --------------------------------------------------------------------------
  // countUsers — the platform-wide total, active/suspended split
  // --------------------------------------------------------------------------

  // One aggregate over the WHOLE table (no WHERE, no LIMIT) — deliberately
  // the opposite shape of `_listSql`: that one is a bounded browse page for
  // finding a user to sanction, this one is the true total the admin
  // dashboard needs. `::bigint` is explicit so the driver's row shape is
  // predictable regardless of table size.
  static const String _countSql = '''
SELECT
  count(*)::bigint AS total,
  count(*) FILTER (WHERE status = 'active')::bigint AS active,
  count(*) FILTER (WHERE status = 'suspended')::bigint AS suspended
FROM identity.users
''';

  @override
  Future<Result<UserCounts>> countUsers() async {
    final result = await _connection.query(_countSql);
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>(:final value) => _mapCounts(value),
    };
  }

  Result<UserCounts> _mapCounts(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      // count(*) always returns exactly one row; an empty result is a
      // corrupt read, mirroring `_mapCount` in the notification repository.
      return Result.err(_corrupt('counts', 'count query returned no row'));
    }
    final row = rows.first;
    return Result.ok(
      UserCounts(
        total: _asInt(row['total']),
        active: _asInt(row['active']),
        suspended: _asInt(row['suspended']),
      ),
    );
  }

  // `count(*)` comes back as `bigint`, which the driver may hand over as an
  // `int` or as something that only knows how to print itself (mirrors
  // `PostgresFixturePredictionTallyReader._count`).
  static int _asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw == null) return 0;
    return int.tryParse(raw.toString()) ?? 0;
  }

  Result<List<User>> _mapMany(List<Map<String, dynamic>> rows) {
    final users = <User>[];
    for (final row in rows) {
      final mapped = _mapOne(row);
      if (mapped is Err<User>) return Result.err(mapped.error);
      users.add((mapped as Ok<User>).value);
    }
    return Result.ok(List<User>.unmodifiable(users));
  }

  // Escapes ILIKE metacharacters so a search term is matched literally
  // (Postgres' default LIKE/ILIKE escape char is backslash).
  static String _escapeLike(String raw) =>
      raw.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');

  // --------------------------------------------------------------------------
  // Row mapping (mirrors PostgresUserDirectory._mapSingleRow)
  // --------------------------------------------------------------------------

  Result<User> _mapOne(Map<String, dynamic> row) {
    final idResult = UserId.tryParse(row['id']?.toString());
    if (idResult is Err<UserId>) {
      return Result.err(_corrupt('id', idResult.error.message));
    }
    final roleResult = PlatformRole.tryParse(row['role']?.toString());
    if (roleResult is Err<PlatformRole>) {
      return Result.err(_corrupt('role', roleResult.error.message));
    }
    final status = _statusFrom(row['status']?.toString());
    if (status == null) {
      return Result.err(_corrupt('status', 'unknown status value'));
    }

    return Result.ok(
      User(
        id: (idResult as Ok<UserId>).value,
        email: row['email'] as String?,
        role: (roleResult as Ok<PlatformRole>).value,
        status: status,
        displayName: (row['display_name'] as String?) ?? '',
      ),
    );
  }

  // The domain UserStatus -> the closed `identity.user_status` enum token
  // (migration 0001: 'active' | 'suspended'). Exhaustive over the closed set.
  static String _statusToken(UserStatus status) => switch (status) {
    UserStatus.active => 'active',
    UserStatus.suspended => 'suspended',
  };

  static UserStatus? _statusFrom(String? raw) {
    switch (raw) {
      case 'active':
        return UserStatus.active;
      case 'suspended':
        return UserStatus.suspended;
      default:
        return null;
    }
  }

  // A stored row that fails to map indicates data corruption or schema drift —
  // an infrastructure fault, surfaced as transient rather than blamed on the
  // caller (identical code/shape to the directory adapter's guard).
  static AppError _corrupt(String field, String detail) => AppError.transient(
    'identity.row_corrupt',
    'Stored user has invalid $field: $detail',
  );

  // A write-check violation (e.g. 23514 on the status enum domain) is a
  // storage-only integrity conflict; map it to an invariant so the use-case
  // sees a typed failure rather than a bare transient. Any other driver failure
  // (including a plain connection loss) passes through as the original
  // transient error.
  AppError _reclassify(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    final code = cause.code;
    if (code == '23514') {
      return const AppError.invariant(
        'identity.status_invalid',
        'The status write violated a user integrity rule',
      );
    }
    return error;
  }
}
