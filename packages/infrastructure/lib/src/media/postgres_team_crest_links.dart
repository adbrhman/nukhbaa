import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/common/ttl_cache.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared/shared.dart';

/// Postgres-backed [TeamCrestLinks] (script 398a, migration 0230).
///
/// The links are read by every start of the app (through `GET /crests`), so
/// they are held for [ttl] and dropped by every upload made through this
/// adapter: the owner's upload reaches the next start at once on this
/// server, and within [ttl] after an upload made elsewhere. The link, its
/// replacement and the `uploaded` event are one statement.
///
/// Total: never throws; a malformed row is a transient `media.row_corrupt`.
final class PostgresTeamCrestLinks implements TeamCrestLinks {
  /// Creates the adapter over [_connection]; [now] is injectable for tests.
  PostgresTeamCrestLinks(
    this._connection, {
    this.ttl = const Duration(minutes: 5),
    DateTime Function() now = DateTime.now,
  }) : _held = TtlCache<int, List<TeamCrestLink>>(
         ttl: ttl,
         maxEntries: 1,
         now: now,
       );

  final PostgresConnection _connection;

  /// How long the links are held.
  final Duration ttl;

  final TtlCache<int, List<TeamCrestLink>> _held;

  static const String _listSql = '''
SELECT l.team_id::text AS team_id, l.object_path, l.byte_size, l.uploaded_at
FROM media.team_crest_links l
ORDER BY l.team_id
''';

  // The statement of `pg_temp.upload` in
  // `supabase/tests/0230_team_crest_links_test.sql`, its arguments as named
  // parameters.
  static const String _uploadSql = '''
WITH linked AS (
  INSERT INTO media.team_crest_links (team_id, object_path, byte_size, uploaded_by)
  VALUES (@team::uuid, @path::text, @size::integer, @by::uuid)
  ON CONFLICT (team_id) DO UPDATE
  SET object_path = excluded.object_path,
      byte_size = excluded.byte_size,
      uploaded_at = now(),
      uploaded_by = excluded.uploaded_by
  RETURNING team_id
)
INSERT INTO media.crest_events (slug, action, reason, actor_id, team_id)
SELECT NULL, 'uploaded', @reason::text, @by::uuid, l.team_id
FROM linked l
RETURNING id
''';

  @override
  Future<Result<List<TeamCrestLink>>> links() async {
    final List<TeamCrestLink>? held = _held.read(0);
    if (held != null) return Result.ok(held);
    final int startedAt = _held.generation;
    final result = await _connection.query(_listSql);
    if (result is Err<List<Map<String, dynamic>>>) {
      return Result.err(result.error);
    }
    final List<TeamCrestLink> found = <TeamCrestLink>[];
    for (final Map<String, dynamic> row
        in (result as Ok<List<Map<String, dynamic>>>).value) {
      final Object? id = row['team_id'];
      final Object? path = row['object_path'];
      final Object? size = row['byte_size'];
      final DateTime? at = _time(row['uploaded_at']);
      final Result<TeamRef> team = TeamRef.tryParse(id is String ? id : null);
      if (team is Err<TeamRef> ||
          path is! String ||
          size is! int ||
          at == null) {
        return const Result.err(_corrupt);
      }
      found.add(
        TeamCrestLink(
          team: (team as Ok<TeamRef>).value,
          objectPath: path,
          byteSize: size,
          uploadedAt: at,
        ),
      );
    }
    final List<TeamCrestLink> list = List<TeamCrestLink>.unmodifiable(found);
    _held.write(0, list, startedAt: startedAt);
    return Result.ok(list);
  }

  @override
  Future<Result<bool>> upload({
    required TeamRef team,
    required String objectPath,
    required int byteSize,
    required String reason,
    required UserId by,
  }) async {
    final result = await _connection.query(
      _uploadSql,
      parameters: {
        'team': team.value,
        'path': objectPath,
        'size': byteSize,
        'by': by.value,
        'reason': reason,
      },
    );
    _held.clear();
    if (result is Err<List<Map<String, dynamic>>>) {
      return _unknownTeam(result.error)
          ? const Result.ok(false)
          : Result.err(result.error);
    }
    final List<Map<String, dynamic>> rows =
        (result as Ok<List<Map<String, dynamic>>>).value;
    return rows.isEmpty ? const Result.err(_corrupt) : const Result.ok(true);
  }

  /// Whether [error] is the foreign key of `team_crest_links.team_id`: there
  /// is no such team. (The uploader's key is another constraint and stays
  /// an error.)
  static bool _unknownTeam(AppError error) {
    final Object? cause = error.cause;
    return cause is ServerException &&
        cause.code == '23503' &&
        cause.constraintName == 'team_crest_links_team_fkey';
  }

  static DateTime? _time(Object? raw) => switch (raw) {
    final DateTime t => t.toUtc(),
    final String s => DateTime.tryParse(s)?.toUtc(),
    _ => null,
  };

  static const AppError _corrupt = AppError.transient(
    'media.row_corrupt',
    'A team crest row is invalid',
  );
}
