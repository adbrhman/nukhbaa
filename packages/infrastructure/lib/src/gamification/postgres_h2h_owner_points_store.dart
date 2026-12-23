import 'dart:convert';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_reserve_store.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

// NK451b
/// Postgres adapter for [H2hOwnerPointsStore] (migration 0251).
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2).
final class PostgresH2hOwnerPointsStore implements H2hOwnerPointsStore {
  /// Creates the store over [_connection].
  const PostgresH2hOwnerPointsStore(this._connection);

  final PostgresConnection _connection;

  /// The month's moved players who hold a seat after the move.
  static const String movedSql = '''
SELECT DISTINCT m.user_id::text AS user_id,
       u.display_name           AS display_name,
       u.email                  AS email
FROM gamification.h2h_movements m
JOIN identity.users u ON u.id = m.user_id
WHERE m.month_start = @month::date
  AND (m.kind IN ('seat_move_down', 'seat_move_up', 'reserve_move_up',
                  'vacancy_filled')
       OR (m.kind = 'reserve_move_down' AND m.to_league_id IS NOT NULL))
ORDER BY 2, 1
''';

  /// The month's additions, oldest first.
  static const String entriesSql = '''
SELECT user_id::text AS user_id,
       points        AS points,
       reason        AS reason,
       created_at    AS created_at
FROM gamification.h2h_owner_points
WHERE month_start = @month::date
ORDER BY created_at, id
''';

  /// One addition.
  static const String insertSql = '''
INSERT INTO gamification.h2h_owner_points
  (id, month_start, user_id, points, reason, added_by)
VALUES (@id::uuid, @month::date, @user_id::uuid, @points::smallint,
        @reason::text, @by::uuid)
''';

  @override
  Future<Result<List<H2hMovedPlayer>>> movedOf(DateTime monthStart) async {
    final result = await _connection.query(
      movedSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final players = <H2hMovedPlayer>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      if (user is Err<UserId>) {
        return Result.err(_corrupt());
      }
      players.add(
        H2hMovedPlayer(
          userId: (user as Ok<UserId>).value,
          email: row['email']?.toString(),
          displayName: row['display_name']?.toString(),
        ),
      );
    }
    return Result.ok(List<H2hMovedPlayer>.unmodifiable(players));
  }

  @override
  Future<Result<List<H2hOwnerPointsEntry>>> entriesOf(
    DateTime monthStart,
  ) async {
    final result = await _connection.query(
      entriesSql,
      parameters: {'month': _isoDay(monthStart)},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final entries = <H2hOwnerPointsEntry>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final user = UserId.tryParse(row['user_id']?.toString());
      final points = int.tryParse(row['points']?.toString() ?? '');
      final createdAt = DateTime.tryParse(row['created_at']?.toString() ?? '');
      if (user is Err<UserId> || points == null || createdAt == null) {
        return Result.err(_corrupt());
      }
      entries.add(
        H2hOwnerPointsEntry(
          userId: (user as Ok<UserId>).value,
          points: points,
          reason: row['reason']?.toString() ?? '',
          createdAt: createdAt.toUtc(),
        ),
      );
    }
    return Result.ok(List<H2hOwnerPointsEntry>.unmodifiable(entries));
  }

  @override
  Future<Result<void>> add({
    required String id,
    required String logId,
    required DateTime monthStart,
    required UserId userId,
    required int points,
    required String reason,
    required UserId by,
  }) async {
    final month = _isoDay(monthStart);
    final result = await _connection.runInTransaction<void>((tx) async {
      final inserted = await tx.query(
        insertSql,
        parameters: {
          'id': id,
          'month': month,
          'user_id': userId.value,
          'points': points,
          'reason': reason,
          'by': by.value,
        },
      );
      if (inserted is Err<List<Map<String, dynamic>>>) {
        return Result.err(inserted.error);
      }
      final logged = await tx.query(
        PostgresH2hReserveStore.logSql,
        parameters: {
          'id': logId,
          'action': H2hAdminActionKind.pointsAdded.wireName,
          'actor': by.value,
          'detail': jsonEncode({
            'month': month,
            'user_id': userId.value,
            'points': points,
            'reason': reason,
          }),
        },
      );
      if (logged is Err<List<Map<String, dynamic>>>) {
        return Result.err(logged.error);
      }
      return const Result.ok(null);
    });
    return switch (result) {
      Err<void>(:final error) => Result.err(_refusal(error)),
      Ok<void>() => result,
    };
  }

  static AppError _refusal(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return switch (cause.constraintName) {
      'h2h_owner_points_moved_player' => const AppError.invariant(
        'h2h.player_not_moved',
        'This player did not move this month',
      ),
      'h2h_owner_points_month_fkey' => const AppError.invariant(
        'h2h.month_not_drawn',
        'The month has no draw yet',
      ),
      _ => error,
    };
  }

  static String _isoDay(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static AppError _corrupt() => const AppError.transient(
    'gamification.h2h_row_corrupt',
    'A stored head-to-head points row could not be read',
  );
}
