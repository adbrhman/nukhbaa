/// NK388: PostgresH2hInactiveReader reads its rows as the database gives
/// them, and a corrupt row is an error. The SQL itself is run end to end
/// by supabase/tests/0229_h2h_late_seats_test.sql.
library;

import 'package:application/application.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/gamification/postgres_h2h_inactive_reader.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._rows);

  final List<Map<String, dynamic>> _rows;
  final List<String> sqls = [];
  final List<Map<String, Object?>> parameters = [];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    this.parameters.add(parameters);
    return Result.ok(_rows);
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

void main() {
  test('reads each kind with its days, in the order given', () async {
    final connection = _FakeConnection([
      {
        'user_id': '00000000-0000-4000-9000-000000000001',
        'display_name': 'سالم',
        'kind': 'absent',
        'days': 4,
      },
      {
        'user_id': '00000000-0000-4000-9000-000000000002',
        'display_name': null,
        'kind': 'never_predicted',
        'days': BigInt.from(61),
      },
    ]);

    final result = await PostgresH2hInactiveReader(
      connection,
    ).inactiveAt(DateTime.utc(2026, 12, 9, 12));

    final players = (result as Ok<List<H2hInactivePlayer>>).value;
    expect(
      [for (final p in players) (p.userId.value, p.kind, p.days)],
      [
        ('00000000-0000-4000-9000-000000000001', H2hInactiveKind.absent, 4),
        (
          '00000000-0000-4000-9000-000000000002',
          H2hInactiveKind.neverPredicted,
          61,
        ),
      ],
    );
    expect(players.last.displayName, isNull);
    expect(connection.sqls.single, PostgresH2hInactiveReader.inactiveSql);
    expect(connection.parameters.single, {'now': '2026-12-09T12:00:00.000Z'});
  });

  test('an unknown kind is an error, never a guess', () async {
    final result = await PostgresH2hInactiveReader(
      _FakeConnection([
        {
          'user_id': '00000000-0000-4000-9000-000000000001',
          'display_name': null,
          'kind': 'other',
          'days': 1,
        },
      ]),
    ).inactiveAt(DateTime.utc(2026, 12, 9));

    expect(result, isA<Err<List<H2hInactivePlayer>>>());
  });
}
