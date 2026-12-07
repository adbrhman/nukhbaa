import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for the oldest Google Play build the service still
/// supports (migration 0206, script 253): `min_play_build_number` on the one
/// row of `ops.app_update_policy`.
///
/// It answers the [AppUpdatePolicyStore] port, as the APK minimum's
/// [PostgresAppUpdatePolicyStore] does, so the same
/// [CachedAppUpdatePolicyStore] holds it and the use-cases take it as a
/// second policy. Writing it never touches `min_build_number`.
///
/// It also answers [PlayMinBuildChangeStore] (migration 0234, script
/// sec02c): [change] reads the figure it replaces, writes the new one and
/// records the change in `ops.play_min_build_changes`, all in one
/// transaction. The plain [setMinSupportedBuild] records nothing and is
/// not to be used for a Play change once the use-case calls [change]
/// (script sec02d).
///
/// Total (Application ADR, Section 2): never throws, binds every value
/// through a `@named` parameter (Security ADR, Section 2). Both statements
/// are checked against the real schema by
/// `supabase/tests/0206_play_min_build_test.sql`; keep them identical.
final class PostgresPlayUpdatePolicyStore
    implements AppUpdatePolicyStore, PlayMinBuildChangeStore {
  /// Creates the store over [_connection].
  const PostgresPlayUpdatePolicyStore(this._connection);

  final PostgresConnection _connection;

  /// Reads the Play minimum.
  static const String readSql = '''
SELECT min_play_build_number AS min_build_number
FROM ops.app_update_policy
WHERE id
''';

  /// Writes the Play minimum (null clears it), creating the row if 0113's
  /// insert is somehow missing.
  static const String writeSql = '''
INSERT INTO ops.app_update_policy (id, min_play_build_number, updated_by, updated_at)
VALUES (true, @min_build_number::integer, @updated_by::uuid, now())
ON CONFLICT (id) DO UPDATE
SET min_play_build_number = excluded.min_play_build_number,
    updated_by            = excluded.updated_by,
    updated_at            = excluded.updated_at
RETURNING min_play_build_number AS min_build_number
''';

  /// Reads the Play minimum and locks the row until the transaction ends, so
  /// the figure recorded as the previous one is the one [writeSql] replaces
  /// even when two changes race. No row (0113's insert is missing) reads as
  /// none set.
  static const String previousForUpdateSql = '''
SELECT min_play_build_number AS previous_build
FROM ops.app_update_policy
WHERE id
FOR UPDATE
''';

  /// Records one change (migration 0234); the columns and the reason bound
  /// are those of `ops.play_min_build_changes`.
  static const String recordChangeSql = '''
INSERT INTO ops.play_min_build_changes
  (previous_build, new_build, changed_by, reason)
VALUES (@previous_build::integer, @new_build::integer, @changed_by::uuid,
        @reason::text)
''';

  @override
  Future<Result<int?>> minSupportedBuild() async {
    final result = await _connection.query(readSql);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    return Result.ok(
      rows.isEmpty ? null : _int(rows.first['min_build_number']),
    );
  }

  @override
  Future<Result<int?>> setMinSupportedBuild({
    required int? buildNumber,
    required UserId by,
  }) async {
    final result = await _connection.query(
      writeSql,
      parameters: {'min_build_number': buildNumber, 'updated_by': by.value},
    );
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final rows = (result as Ok<List<Map<String, dynamic>>>).value;
    return Result.ok(
      rows.isEmpty ? null : _int(rows.first['min_build_number']),
    );
  }

  @override
  Future<Result<int?>> change({
    required int? buildNumber,
    required UserId by,
    required String reason,
  }) {
    // The table bounds the reason as typed; the use-case checks the trimmed
    // text, so the trimmed text is what is kept.
    final String why = reason.trim();
    return _connection.runInTransaction<int?>((tx) async {
      final previousRead = await tx.query(previousForUpdateSql);
      if (previousRead is Err<List<Map<String, dynamic>>>) {
        return Result.err(previousRead.error);
      }
      final previousRows =
          (previousRead as Ok<List<Map<String, dynamic>>>).value;
      final int? previous = previousRows.isEmpty
          ? null
          : _int(previousRows.first['previous_build']);

      final written = await tx.query(
        writeSql,
        parameters: {'min_build_number': buildNumber, 'updated_by': by.value},
      );
      if (written is Err<List<Map<String, dynamic>>>) {
        return Result.err(written.error);
      }
      final writtenRows = (written as Ok<List<Map<String, dynamic>>>).value;

      final recorded = await tx.query(
        recordChangeSql,
        parameters: {
          'previous_build': previous,
          'new_build': buildNumber,
          'changed_by': by.value,
          'reason': why,
        },
      );
      if (recorded is Err<List<Map<String, dynamic>>>) {
        // Returning an error rolls the write back: no change without its
        // record.
        return Result.err(recorded.error);
      }
      final int? stored = writtenRows.isEmpty
          ? null
          : _int(writtenRows.first['min_build_number']);
      return Result.ok(stored);
    });
  }

  static int? _int(Object? value) => switch (value) {
    final int v => v,
    final num v => v.toInt(),
    _ => null,
  };
}
