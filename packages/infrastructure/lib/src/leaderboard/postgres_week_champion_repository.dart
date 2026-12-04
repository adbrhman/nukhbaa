import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// Postgres adapter for [WeekChampionRepository] (migration 0231).
///
/// A week is named by its Monday, a `date` in Riyadh time: it is sent as the
/// `YYYY-MM-DD` of [WeekWindow.key] and read back as text (`to_char`), so no
/// time zone ever touches it.
///
/// **Active and archived.** A crowning is never deleted: [replace] sets
/// `superseded_at`/`superseded_by` on the standing row and then inserts the
/// new one, in one transaction and in that order (the partial unique index
/// allows one standing row per week). Every read except [historyOf] and the
/// picture writes name `superseded_at IS NULL`: a superseded row is final to
/// the trigger, even its picture, so an update that reached it would fail the
/// whole statement.
///
/// The database refuses a second standing champion, a player who did not
/// play the week, a champion on the podium, a week that has not started and a
/// blank owner reason; [refusalOf] words those refusals.
///
/// Total: never throws, binds every value through a `@named` parameter.
final class PostgresWeekChampionRepository implements WeekChampionRepository {
  /// Creates the repository over [_connection].
  const PostgresWeekChampionRepository(this._connection);

  final PostgresConnection _connection;

  static const String _columns = '''
SELECT to_char(c.week_start, 'YYYY-MM-DD') AS week_start,
       c.user_id::text AS user_id,
       u.display_name,
       c.points,
       c.exact_count,
       c.decided_count,
       c.source,
       c.reason,
       c.crowned_at,
       c.crowned_by::text AS crowned_by,
       c.superseded_at,
       c.superseded_by::text AS superseded_by,
       c.photo_updated_at,
       u.avatar_updated_at
FROM competition.week_champions c
JOIN identity.users u ON u.id = c.user_id
''';

  /// The standing champion of one week.
  static const String activeSql =
      '${_columns}WHERE c.week_start = @week_start::date\n'
      '  AND c.superseded_at IS NULL\n';

  /// Every crowning of one week, the archived ones too, oldest first.
  static const String historySql =
      '${_columns}WHERE c.week_start = @week_start::date\n'
      'ORDER BY c.crowned_at, c.id\n';

  /// The standing champions, newest week first.
  static const String listSql =
      '${_columns}WHERE c.superseded_at IS NULL\n'
      'ORDER BY c.week_start DESC, c.id DESC\n'
      'LIMIT @limit::int\n';

  /// One crowning, born standing.
  static const String crownSql = '''
INSERT INTO competition.week_champions
  (week_start, user_id, points, exact_count, decided_count, source, reason,
   crowned_at, crowned_by)
VALUES
  (@week_start::date, @user_id::uuid, @points::int, @exact_count::int,
   @decided_count::int, @source::text, @reason::text,
   @crowned_at::timestamptz, @crowned_by::uuid)
''';

  /// Archives the standing crowning of one week; a row back means there was
  /// one.
  static const String supersedeSql = '''
UPDATE competition.week_champions
SET superseded_at = @superseded_at::timestamptz,
    superseded_by = @superseded_by::uuid
WHERE week_start = @week_start::date
  AND superseded_at IS NULL
RETURNING id
''';

  /// Sets the celebration picture of a standing champion, or of a standing
  /// podium place (0231): a player is never both in one week. Superseded
  /// rows are final, so they are left out of the update.
  static const String setPhotoSql = '''
WITH champion AS (
  UPDATE competition.week_champions
  SET photo_bytes = @bytes,
      photo_mime = @mime,
      photo_updated_at = @now::timestamptz
  WHERE week_start = @week_start::date
    AND user_id = @user_id::uuid
    AND superseded_at IS NULL
  RETURNING user_id
),
podium AS (
  UPDATE competition.week_podium
  SET photo_bytes = @bytes,
      photo_mime = @mime,
      photo_updated_at = @now::timestamptz
  WHERE week_start = @week_start::date
    AND user_id = @user_id::uuid
    AND superseded_at IS NULL
  RETURNING user_id
)
SELECT user_id::text AS user_id FROM champion
UNION ALL
SELECT user_id::text AS user_id FROM podium
''';

  /// The picture of a standing place, champion or podium.
  static const String photoSql = '''
SELECT photo_bytes, photo_mime, photo_updated_at
FROM competition.week_champions
WHERE week_start = @week_start::date
  AND user_id = @user_id::uuid
  AND superseded_at IS NULL
UNION ALL
SELECT photo_bytes, photo_mime, photo_updated_at
FROM competition.week_podium
WHERE week_start = @week_start::date
  AND user_id = @user_id::uuid
  AND superseded_at IS NULL
LIMIT 1
''';

  @override
  Future<Result<WeekChampion?>> activeOf(WeekWindow week) async {
    final rows = await _read(activeSql, {'week_start': week.key});
    return switch (rows) {
      Err<List<WeekChampion>>(:final error) => Result.err(error),
      Ok<List<WeekChampion>>(:final value) => Result.ok(
        value.isEmpty ? null : value.first,
      ),
    };
  }

  @override
  Future<Result<List<WeekChampion>>> historyOf(WeekWindow week) =>
      _read(historySql, {'week_start': week.key});

  @override
  Future<Result<List<WeekChampion>>> list({required int limit}) =>
      _read(listSql, {'limit': limit});

  @override
  Future<Result<void>> crown({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required WeekCrownSource source,
    required UserId crownedBy,
    required DateTime crownedAt,
    String? reason,
  }) async {
    final result = await _connection.query(
      crownSql,
      parameters: _crownParameters(
        week: week,
        champion: champion,
        source: source,
        reason: reason,
        crownedBy: crownedBy,
        crownedAt: crownedAt,
      ),
    );
    return switch (result) {
      Ok<List<Map<String, dynamic>>>() => const Result.ok(null),
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(
        _refusal(error),
      ),
    };
  }

  @override
  Future<Result<void>> replace({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required String reason,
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
      if ((superseded as Ok<List<Map<String, dynamic>>>).value.isEmpty) {
        return const Result.err(
          AppError.invariant(
            'week.not_crowned',
            'لا بطل لهذا الأسبوع ليُستبدل',
          ),
        );
      }
      final inserted = await tx.query(
        crownSql,
        parameters: _crownParameters(
          week: week,
          champion: champion,
          source: WeekCrownSource.owner,
          reason: reason,
          crownedBy: replacedBy,
          crownedAt: replacedAt,
        ),
      );
      if (inserted is Err<List<Map<String, dynamic>>>) {
        return Result.err(inserted.error);
      }
      return const Result.ok(null);
    });
    return switch (result) {
      Ok<void>() => const Result.ok(null),
      Err<void>(:final error) => Result.err(_refusal(error)),
    };
  }

  @override
  Future<Result<bool>> setPhoto({
    required WeekWindow week,
    required UserId user,
    required List<int> bytes,
    required String mime,
    required DateTime now,
  }) async {
    final result = await _connection.query(
      setPhotoSql,
      parameters: {
        'week_start': week.key,
        'user_id': user.value,
        // Uint8List, never a bare List<int>: see PostgresUserDirectory -- a
        // List<int> is sent as an integer ARRAY and lands as its text form.
        'bytes': Uint8List.fromList(bytes),
        'mime': mime,
        'now': now.toUtc(),
      },
    );
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>(:final value) => Result.ok(
        value.isNotEmpty,
      ),
    };
  }

  @override
  Future<Result<StoredAvatar?>> photo({
    required WeekWindow week,
    required UserId user,
  }) async {
    final result = await _connection.query(
      photoSql,
      parameters: {'week_start': week.key, 'user_id': user.value},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    if (rows.isEmpty) {
      return const Result.ok(null);
    }
    final Object? bytes = rows.first['photo_bytes'];
    final Object? mime = rows.first['photo_mime'];
    final Object? updatedAt = rows.first['photo_updated_at'];
    if (bytes == null || mime == null || updatedAt == null) {
      return const Result.ok(null);
    }
    if (bytes is! List<int> || mime is! String || updatedAt is! DateTime) {
      return Result.err(_corrupt('picture'));
    }
    return Result.ok(
      StoredAvatar(bytes: bytes, mime: mime, updatedAt: updatedAt.toUtc()),
    );
  }

  /// The words of a database refusal, by the constraint that raised it, or
  /// null when the constraint is not one of the week's crowning.
  ///
  /// The driver's `ServerException` has no public constructor, so this takes
  /// the constraint's name: the mapping is tested without a database.
  static AppError? refusalOf(String constraint) => switch (constraint) {
    // The trigger's own check, and the partial unique index that backs it
    // when two crownings race.
    'week_champions_one_active' ||
    'week_champions_one_active_idx' => const AppError.invariant(
      'week.already_crowned',
      'هذا الأسبوع متوَّج مسبقًا',
    ),
    'week_champions_not_on_podium' => const AppError.invariant(
      'week.player_on_podium',
      'اللاعب على منصة هذا الأسبوع: أزل مركزه منها أولًا',
    ),
    'week_champions_played' => const AppError.invariant(
      'week.player_not_in_week',
      'اللاعب لم يشارك في هذا الأسبوع',
    ),
    'week_champions_started' => const AppError.invariant(
      'week.crown_too_early',
      'الأسبوع لم يبدأ بعد',
    ),
    'week_champions_reason_check' => const AppError.validation(
      'week.reason_required',
      'اكتب سبب القرار',
    ),
    _ => null,
  };

  static AppError _refusal(AppError error) {
    final cause = error.cause;
    if (cause is! ServerException) {
      return error;
    }
    return refusalOf(cause.constraintName ?? '') ?? error;
  }

  static Map<String, Object?> _crownParameters({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required WeekCrownSource source,
    required String? reason,
    required UserId crownedBy,
    required DateTime crownedAt,
  }) => {
    'week_start': week.key,
    'user_id': champion.userId.value,
    'points': champion.points,
    'exact_count': champion.exactCount,
    'decided_count': champion.decidedCount,
    'source': source.name,
    'reason': reason,
    'crowned_at': crownedAt.toUtc(),
    'crowned_by': crownedBy.value,
  };

  Future<Result<List<WeekChampion>>> _read(
    String sql,
    Map<String, Object?> parameters,
  ) async {
    final result = await _connection.query(sql, parameters: parameters);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final out = <WeekChampion>[];
    for (final row in (result as Ok<List<Map<String, dynamic>>>).value) {
      final mapped = _champion(row);
      if (mapped is Err<WeekChampion>) {
        return Result.err(mapped.error);
      }
      out.add((mapped as Ok<WeekChampion>).value);
    }
    return Result.ok(List<WeekChampion>.unmodifiable(out));
  }

  static Result<WeekChampion> _champion(Map<String, dynamic> row) {
    final Object? weekStart = row['week_start'];
    final Object? userId = row['user_id'];
    final Object? crownedBy = row['crowned_by'];
    final Object? crownedAt = row['crowned_at'];
    final WeekCrownSource? source = switch (row['source']) {
      'auto' => WeekCrownSource.auto,
      'owner' => WeekCrownSource.owner,
      _ => null,
    };
    if (weekStart is! String ||
        userId is! String ||
        crownedBy is! String ||
        crownedAt is! DateTime ||
        source == null) {
      return Result.err(_corrupt('champion'));
    }
    final Result<WeekWindow> week = WeekWindow.tryParse(weekStart);
    if (week is Err<WeekWindow>) {
      return Result.err(_corrupt('week'));
    }
    final Object? reason = row['reason'];
    final Object? supersededAt = row['superseded_at'];
    final Object? supersededBy = row['superseded_by'];
    final Object? photoAt = row['photo_updated_at'];
    final Object? avatarAt = row['avatar_updated_at'];
    return Result.ok(
      WeekChampion(
        week: (week as Ok<WeekWindow>).value,
        userId: UserId(userId),
        displayName: (row['display_name'] as String?) ?? '',
        points: _int(row['points']),
        exactCount: _int(row['exact_count']),
        decidedCount: _int(row['decided_count']),
        source: source,
        reason: reason is String ? reason : null,
        crownedAt: crownedAt.toUtc(),
        crownedBy: UserId(crownedBy),
        supersededAt: supersededAt is DateTime ? supersededAt.toUtc() : null,
        supersededBy: supersededBy is String ? UserId(supersededBy) : null,
        photoUpdatedAt: photoAt is DateTime ? photoAt.toUtc() : null,
        avatarUpdatedAt: avatarAt is DateTime ? avatarAt.toUtc() : null,
      ),
    );
  }

  static AppError _corrupt(String what) => AppError.transient(
    'week.row_corrupt',
    'a week_champions row carries an unreadable $what',
  );

  static int _int(Object? value) => switch (value) {
    final int v => v,
    final BigInt v => v.toInt(),
    _ => 0,
  };
}
