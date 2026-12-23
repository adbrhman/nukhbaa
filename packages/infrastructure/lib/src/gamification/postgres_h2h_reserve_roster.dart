import 'dart:convert';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_reserve_store.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// Postgres adapter for [H2hReserveRoster] (migrations 0251 and 0252).
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2).
// NK451a
final class PostgresH2hReserveRoster implements H2hReserveRoster {
  /// Creates the roster over [_connection].
  const PostgresH2hReserveRoster(this._connection);

  final PostgresConnection _connection;

  /// The month's reserves with their accounts.
  static const String listSql = '''
SELECT r.user_id::text AS user_id,
       u.email         AS email,
       u.display_name  AS display_name
FROM gamification.h2h_reserves r
JOIN identity.users u ON u.id = r.user_id
WHERE r.month_start = @month::date
ORDER BY r.created_at, r.user_id
''';

  /// The active accounts of an email (two are enough to refuse).
  static const String activeUserSql = '''
SELECT id::text AS user_id
FROM identity.users
WHERE lower(email) = lower(@email) AND status = 'active'
LIMIT 2
''';

  /// Adds a reserve; no row back when he is one already.
  static const String insertSql = '''
INSERT INTO gamification.h2h_reserves (month_start, user_id, added_by)
VALUES (@month::date, @user_id::uuid, @by::uuid)
ON CONFLICT (month_start, user_id) DO NOTHING
RETURNING user_id::text AS user_id
''';

  /// Removes the month's reserve of an email.
  static const String deleteSql = '''
DELETE FROM gamification.h2h_reserves r
USING identity.users u
WHERE u.id = r.user_id
  AND r.month_start = @month::date
  AND lower(u.email) = lower(@email)
RETURNING r.user_id::text AS user_id
''';

  @override
  Future<Result<List<H2hReserveEntry>>> listOf(DateTime monthStart) async {
    final result = await _connection.query(
      listSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final entries = <H2hReserveEntry>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      if (user is Err<UserId>) {
        return const Result.err(
          AppError.transient(
            'gamification.h2h_row_corrupt',
            'A stored head-to-head reserve row could not be read',
          ),
        );
      }
      entries.add(
        H2hReserveEntry(
          userId: (user as Ok<UserId>).value,
          email: row['email']?.toString(),
          displayName: row['display_name']?.toString(),
        ),
      );
    }
    return Result.ok(List<H2hReserveEntry>.unmodifiable(entries));
  }

  @override
  Future<Result<bool>> add({
    required DateTime monthStart,
    required String email,
    required UserId by,
    required String logId,
  }) async {
    final month = _isoDay(monthStart);
    final result = await _connection.runInTransaction<bool>((tx) async {
      final found = await tx.query(activeUserSql, parameters: {'email': email});
      if (found is Err<List<Map<String, dynamic>>>) {
        return Result.err(found.error);
      }
      final users = (found as Ok<List<Map<String, dynamic>>>).value;
      if (users.length != 1) {
        return Result.err(
          users.isEmpty
              ? const AppError.invariant(
                  'h2h.reserve_unknown_email',
                  'No active account has this email',
                )
              : const AppError.invariant(
                  'h2h.reserve_ambiguous_email',
                  'More than one account has this email',
                ),
        );
      }
      final userId = users.single['user_id']?.toString();
      final inserted = await tx.query(
        insertSql,
        parameters: {'month': month, 'user_id': userId, 'by': by.value},
      );
      if (inserted is Err<List<Map<String, dynamic>>>) {
        return Result.err(inserted.error);
      }
      if ((inserted as Ok<List<Map<String, dynamic>>>).value.isEmpty) {
        return const Result.ok(false);
      }
      final logged = await tx.query(
        PostgresH2hReserveStore.logSql,
        parameters: {
          'id': logId,
          'action': H2hAdminActionKind.reserveAdded.wireName,
          'actor': by.value,
          'detail': jsonEncode({'month': month, 'user_id': userId}),
        },
      );
      if (logged is Err<List<Map<String, dynamic>>>) {
        return Result.err(logged.error);
      }
      return const Result.ok(true);
    });
    return _mapped(result);
  }

  @override
  Future<Result<bool>> remove({
    required DateTime monthStart,
    required String email,
    required UserId by,
    required String logId,
  }) async {
    final month = _isoDay(monthStart);
    final result = await _connection.runInTransaction<bool>((tx) async {
      final deleted = await tx.query(
        deleteSql,
        parameters: {'month': month, 'email': email},
      );
      if (deleted is Err<List<Map<String, dynamic>>>) {
        return Result.err(deleted.error);
      }
      final rows = (deleted as Ok<List<Map<String, dynamic>>>).value;
      if (rows.isEmpty) {
        return const Result.ok(false);
      }
      final logged = await tx.query(
        PostgresH2hReserveStore.logSql,
        parameters: {
          'id': logId,
          'action': H2hAdminActionKind.reserveRemoved.wireName,
          'actor': by.value,
          'detail': jsonEncode({
            'month': month,
            'user_id': rows.first['user_id']?.toString(),
          }),
        },
      );
      if (logged is Err<List<Map<String, dynamic>>>) {
        return Result.err(logged.error);
      }
      return const Result.ok(true);
    });
    return _mapped(result);
  }

  static Result<bool> _mapped(Result<bool> result) => switch (result) {
    Err<bool>(:final error) => Result.err(_refusal(error)),
    Ok<bool>() => result,
  };

  /// The guards of 0251 and 0252 in the owner's words.
  static AppError _refusal(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return switch (cause.constraintName) {
      'h2h_reserves_three' => const AppError.invariant(
        'h2h.reserves_full',
        'The month already has three reserves',
      ),
      'h2h_reserves_unseated' => const AppError.invariant(
        'h2h.reserve_seated',
        'This player already has a seat this month',
      ),
      'h2h_reserves_frozen' => const AppError.invariant(
        'h2h.reserves_frozen',
        'The month has started',
      ),
      _ => error,
    };
  }

  static String _isoDay(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
}
