import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/media/postgres_team_crest_links.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _owner = '11111111-1111-4111-8111-111111111111';
const _a = 'c2300000-0000-4000-8000-00000000000a';
const _b = 'c2300000-0000-4000-8000-00000000000b';

/// Answers each query in turn from [_answers].
final class _Connection implements PostgresConnection {
  _Connection(this._answers);

  final List<Result<List<Map<String, dynamic>>>> _answers;
  final List<String> sql = <String>[];
  final List<Map<String, Object?>> parameters = <Map<String, Object?>>[];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    this.sql.add(sql);
    this.parameters.add(parameters);
    return _answers.removeAt(0);
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) => action(this);

  @override
  Future<void> close() async {}
}

Map<String, dynamic> _row(Object? team, String hex, Object? size, Object? at) =>
    {
      'team_id': team,
      'object_path': 'teams/$team.$hex.png',
      'byte_size': size,
      'uploaded_at': at,
    };

Result<List<Map<String, dynamic>>> _rows() => Result.ok(<Map<String, dynamic>>[
  _row(_a, '1a2b3c4d', 1000, DateTime.utc(2026, 12, 2, 10)),
  _row(_b, '00000000', 1, '2026-12-02T11:00:00Z'),
]);

Future<Result<bool>> _upload(PostgresTeamCrestLinks links) => links.upload(
  team: const TeamRef(_a),
  objectPath: 'teams/$_a.ffffffff.png',
  byteSize: 262144,
  reason: 'owner upload',
  by: const UserId(_owner),
);

/// Script 398a: the adapter the composition root wires for the team crests.
/// Its upload statement is the one of `pg_temp.upload` in
/// `supabase/tests/0230_team_crest_links_test.sql`, run on CI. That a team
/// that does not exist becomes `Ok(false)` needs a real `ServerException`,
/// which has no public constructor: the SQL test proves the constraint and
/// its name (`team_crest_links_team_fkey`); check the rest by hand against
/// the live database.
void main() {
  test(
    'reads the links once, holds them, and drops them on an upload',
    () async {
      final connection = _Connection([
        _rows(),
        Result.ok([
          {'id': 1},
        ]),
        Result.ok([_row(_b, '00000000', 1, DateTime.utc(2026, 12, 2, 11))]),
      ]);
      final links = PostgresTeamCrestLinks(connection);

      final first = await links.links();
      final held = await links.links();
      final uploaded = await _upload(links);
      final fresh = await links.links();

      final list = (first as Ok<List<TeamCrestLink>>).value;
      expect(list.map((l) => l.team.value).toList(), [_a, _b]);
      expect(list.first.objectPath, 'teams/$_a.1a2b3c4d.png');
      expect(list.first.byteSize, 1000);
      expect(list.first.uploadedAt, DateTime.utc(2026, 12, 2, 10));
      expect(list.last.uploadedAt, DateTime.utc(2026, 12, 2, 11));
      expect(identical((held as Ok<List<TeamCrestLink>>).value, list), isTrue);
      expect((uploaded as Ok<bool>).value, isTrue);
      expect((fresh as Ok<List<TeamCrestLink>>).value, hasLength(1));
      expect(connection.sql, hasLength(3));
      expect(connection.sql[1], contains('ON CONFLICT (team_id) DO UPDATE'));
      expect(connection.sql[1], contains("'uploaded'"));
      expect(connection.parameters[1], {
        'team': _a,
        'path': 'teams/$_a.ffffffff.png',
        'size': 262144,
        'by': _owner,
        'reason': 'owner upload',
      });
    },
  );

  test('a held list expires after the ttl', () async {
    var now = DateTime.utc(2026, 12, 2, 12);
    final connection = _Connection([_rows(), _rows()]);
    final links = PostgresTeamCrestLinks(connection, now: () => now);

    await links.links();
    now = now.add(const Duration(minutes: 4));
    await links.links();
    expect(connection.sql, hasLength(1));
    now = now.add(const Duration(minutes: 2));
    await links.links();

    expect(connection.sql, hasLength(2));
  });

  test('a malformed row is corrupt', () async {
    final at = DateTime.utc(2026, 12, 2);
    final bad = <Map<String, dynamic>>[
      _row('nope', '1a2b3c4d', 10, at),
      _row(_a, '1a2b3c4d', '10', at),
      _row(_a, '1a2b3c4d', 10, null),
      {..._row(_a, '1a2b3c4d', 10, at), 'object_path': null},
    ];

    for (final row in bad) {
      final result = await PostgresTeamCrestLinks(
        _Connection([
          Result.ok([row]),
        ]),
      ).links();

      expect(
        (result as Err<List<TeamCrestLink>>).error.code,
        'media.row_corrupt',
      );
    }
  });

  test('a failed upload is an error, and still drops the held list', () async {
    final connection = _Connection([
      _rows(),
      const Result.err(AppError.transient('db.down', 'x')),
      _rows(),
    ]);
    final links = PostgresTeamCrestLinks(connection);

    await links.links();
    final failed = await _upload(links);
    await links.links();

    expect((failed as Err<bool>).error.code, 'db.down');
    expect(connection.sql, hasLength(3));
  });

  test('an upload that wrote nothing is corrupt, not "no such team"', () async {
    final result = await _upload(
      PostgresTeamCrestLinks(
        _Connection([const Result.ok(<Map<String, dynamic>>[])]),
      ),
    );

    expect((result as Err<bool>).error.code, 'media.row_corrupt');
  });
}
