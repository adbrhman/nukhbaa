import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// Postgres adapter for [WeekPodiumRepository] (migration 0231).
///
/// A podium is set in one transaction: every place of the week or none. The
/// database refuses a podium for a week not crowned, a champion on it, a
/// player who did not play the week, or a place already set; those refusals
/// are returned as the invariant `week.podium_refused` ([refusalOf]). The
/// pictures are written through `PostgresWeekChampionRepository.setPhoto`,
/// which covers the podium too.
///
/// **Active and archived**, as the champion's: a place is never deleted,
/// [replace] archives the standing places and then sets the new ones in one
/// transaction, and every read names `superseded_at IS NULL`.
///
/// Total: never throws, binds every value through a `@named` parameter.
final class PostgresWeekPodiumRepository implements WeekPodiumRepository {
  /// Creates the repository over [_connection].
  const PostgresWeekPodiumRepository(this._connection);

  final PostgresConnection _connection;

  static const String _columns = '''
SELECT to_char(p.week_start, 'YYYY-MM-DD') AS week_start,
       p.place,
       p.user_id::text AS user_id,
       u.display_name,
       p.points,
       p.exact_count,
       p.decided_count,
       p.photo_updated_at,
       u.avatar_updated_at
FROM competition.week_podium p
JOIN identity.users u ON u.id = p.user_id
WHERE p.superseded_at IS NULL
''';

  /// Every standing place, newest week first, then by place.
  static const String listSql =
      '${_columns}ORDER BY p.week_start DESC, p.place\nLIMIT @limit::int\n';

  /// One week's standing podium, by place.
  static const String ofSql =
      '${_columns}  AND p.week_start = @week_start::date\nORDER BY p.place\n';

  /// One place, born standing.
  static const String setSql = '''
INSERT INTO competition.week_podium
  (week_start, place, user_id, points, exact_count, decided_count, set_at,
   set_by)
VALUES
  (@week_start::date, @place::smallint, @user_id::uuid, @points::int,
   @exact_count::int, @decided_count::int, @set_at::timestamptz,
   @set_by::uuid)
''';

  /// Archives every standing place of one week.
  static const String supersedeSql = '''
UPDATE competition.week_podium
SET superseded_at = @superseded_at::timestamptz,
    superseded_by = @superseded_by::uuid
WHERE week_start = @week_start::date
  AND superseded_at IS NULL
''';

  @override
  Future<Result<List<WeekPodiumPlace>>> list({required int limit}) =>
      _read(listSql, {'limit': limit});

  @override
  Future<Result<List<WeekPodiumPlace>>> of(WeekWindow week) =>
      _read(ofSql, {'week_start': week.key});

  @override
  Future<Result<void>> set({
    required WeekWindow week,
    required List<PodiumPlaceToSet> places,
    required UserId setBy,
    required DateTime setAt,
  }) async {
    final result = await _connection.runInTransaction<void>(
      (tx) => _insertAll(tx, week, places, setBy, setAt),
    );
    return switch (result) {
      Ok<void>() => const Result.ok(null),
      Err<void>(:final error) => Result.err(_refusal(error)),
    };
  }

  @override
  Future<Result<void>> replace({
    required WeekWindow week,
    required List<PodiumPlaceToSet> places,
    required UserId replacedBy,
    required DateTime replacedAt,
  }) async {
    final result = await _connection.runInTransaction<void>((tx) async {
      final superseded = await tx.query(
        supersedeSql,
        parameters: {
          'week_start': week.key,
          'superseded_at': replacedAt.toUtc(),
          'superseded_by': replacedBy.value,
        },
      );
      if (superseded is Err<List<Map<String, dynamic>>>) {
        return Result.err(superseded.error);
      }
      return _insertAll(tx, week, places, replacedBy, replacedAt);
    });
    return switch (result) {
      Ok<void>() => const Result.ok(null),
      Err<void>(:final error) => Result.err(_refusal(error)),
    };
  }

  Future<Result<void>> _insertAll(
    DbExecutor tx,
    WeekWindow week,
    List<PodiumPlaceToSet> places,
    UserId setBy,
    DateTime setAt,
  ) async {
    for (final place in places) {
      final inserted = await tx.query(
        setSql,
        parameters: {
          'week_start': week.key,
          'place': place.place,
          'user_id': place.userId.value,
          'points': place.points,
          'exact_count': place.exactCount,
          'decided_count': place.decidedCount,
          'set_at': setAt.toUtc(),
          'set_by': setBy.value,
        },
      );
      if (inserted is Err<List<Map<String, dynamic>>>) {
        return Result.err(inserted.error);
      }
    }
    return const Result.ok(null);
  }

  Future<Result<List<WeekPodiumPlace>>> _read(
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final result = await _connection.query(sql, parameters: parameters);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final out = <WeekPodiumPlace>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final Object? weekStart = row['week_start'];
      final Object? userId = row['user_id'];
      final int? place = _int(row['place']);
      if (weekStart is! String || userId is! String || place == null) {
        return Result.err(_corrupt());
      }
      final Result<WeekWindow> week = WeekWindow.tryParse(weekStart);
      if (week is Err<WeekWindow>) {
        return Result.err(_corrupt());
      }
      final Object? photoAt = row['photo_updated_at'];
      final Object? avatarAt = row['avatar_updated_at'];
      out.add(
        WeekPodiumPlace(
          week: (week as Ok<WeekWindow>).value,
          place: place,
          userId: UserId(userId),
          displayName: (row['display_name'] as String?) ?? '',
          points: _int(row['points']) ?? 0,
          exactCount: _int(row['exact_count']) ?? 0,
          decidedCount: _int(row['decided_count']) ?? 0,
          photoUpdatedAt: photoAt is DateTime ? photoAt.toUtc() : null,
          avatarUpdatedAt: avatarAt is DateTime ? avatarAt.toUtc() : null,
        ),
      );
    }
    return Result.ok(List<WeekPodiumPlace>.unmodifiable(out));
  }

  /// The 0231 refusals of a podium: one invariant code for the admin, for
  /// every constraint of `week_podium`. Null for any other constraint.
  ///
  /// The driver's `ServerException` has no public constructor, so this takes
  /// the constraint's name: the mapping is tested without a database.
  static AppError? refusalOf(String constraint) =>
      constraint.startsWith('week_podium_')
      ? const AppError.invariant(
          'week.podium_refused',
          'رُفض تثبيت المنصة: حدّث الصفحة وأعد المحاولة',
        )
      : null;

  static AppError _refusal(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return refusalOf(cause.constraintName ?? '') ?? error;
  }

  static AppError _corrupt() => const AppError.transient(
    'week.row_corrupt',
    'a week_podium row could not be read',
  );

  static int? _int(Object? value) => switch (value) {
    final int v => v,
    final BigInt v => v.toInt(),
    _ => null,
  };
}
