import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:shared/shared.dart';

/// Postgres adapter for [WeekCrownNoticeStore] (migration 0231).
///
/// One row per thing the owner was told about a week's automatic crowning,
/// written once and never changed: the primary key is the week, the kind and
/// the signature, so telling the same thing again is a no-op and the insert
/// answers with no row. The database refuses a kind outside
/// [WeekCrownNoticeStore.kinds] and a signature that is empty or longer than
/// 400 characters; that is returned as the query's own error.
///
/// Total: never throws, binds every value through a `@named` parameter.
final class PostgresWeekCrownNoticeStore implements WeekCrownNoticeStore {
  /// Creates the store over [_connection].
  const PostgresWeekCrownNoticeStore(this._connection);

  final PostgresConnection _connection;

  /// Records a notice once; a row back means it is new.
  static const String noticeSql = '''
INSERT INTO competition.week_crown_notices (week_start, kind, signature)
VALUES (@week_start::date, @kind::text, @signature::text)
ON CONFLICT DO NOTHING
RETURNING kind
''';

  @override
  Future<Result<bool>> noteOnce({
    required WeekWindow week,
    required String kind,
    required String signature,
  }) async {
    final result = await _connection.query(
      noticeSql,
      parameters: {
        'week_start': week.key,
        'kind': kind,
        'signature': signature,
      },
    );
    return switch (result) {
      Ok<List<Map<String, dynamic>>>(:final value) => Result.ok(
        value.isNotEmpty,
      ),
      Err<List<Map<String, dynamic>>>(:final error) => Result.err(error),
    };
  }
}
