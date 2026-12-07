import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres-backed [FixtureMonthFreeze] over `competition.season_fixtures`
/// and `competition.month_champions` (migrations 0019 and 0077).
///
/// A fixture is frozen when any season it is linked to has a crowned
/// champion. Read-only: it adds no table, column or migration.
///
/// Total: never throws, binds the fixture through a `@named` parameter.
final class PostgresFixtureMonthFreeze implements FixtureMonthFreeze {
  /// Creates the reader over the shared [PostgresConnection].
  const PostgresFixtureMonthFreeze(this._connection);

  final PostgresConnection _connection;

  static const String _sql = '''
SELECT EXISTS (
  SELECT 1
    FROM competition.season_fixtures sf
    JOIN competition.month_champions mc ON mc.season_id = sf.season_id
   WHERE sf.fixture_id = @fixture_id::uuid
) AS frozen
''';

  @override
  Future<Result<bool>> isFrozen(FixtureRef fixture) async {
    final result = await _connection.query(
      _sql,
      parameters: {'fixture_id': fixture.value},
    );
    return switch (result) {
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
      Ok<List<Map<String, dynamic>>>(:final value) => _frozenOf(value),
    };
  }

  static Result<bool> _frozenOf(List<Map<String, dynamic>> rows) {
    final Object? frozen = rows.isEmpty ? null : rows.first['frozen'];
    if (frozen is bool) {
      return Result.ok(frozen);
    }
    return const Result.err(
      AppError.transient(
        'fixture.freeze_unreadable',
        'the month-crowning check returned no readable answer',
      ),
    );
  }
}
