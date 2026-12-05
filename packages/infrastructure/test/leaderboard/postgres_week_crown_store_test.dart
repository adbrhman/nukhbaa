import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/leaderboard/postgres_week_crown_store.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NK416_04
/// Answers each statement by the first [answers] key its SQL contains.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this.answers);

  final Map<String, Result<List<Map<String, dynamic>>>> answers;
  final List<String> sqls = [];
  final List<Map<String, Object?>> params = [];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    params.add(parameters);
    for (final entry in answers.entries) {
      if (sql.contains(entry.key)) {
        return entry.value;
      }
    }
    return const Result.ok([]);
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

/// The week of Monday 30 November 2026 (Riyadh): Sunday 21:00 UTC to the
/// next Sunday 21:00 UTC.
WeekWindow _week() =>
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

final DateTime _now = DateTime.utc(2026, 12, 6, 22);

/// Hermetic tests of the answer mapping and the statements' shape. The SQL
/// itself has not been run against Postgres.
void main() {
  group('stateOf', () {
    test('maps the row and binds the week span, now and the hours', () async {
      final connection = _FakeConnection({
        'WITH fx AS': Result.ok([
          {
            'fixtures': 9,
            'waiting': 1,
            'waiting_names': 'A × B',
            'skipped': 2,
            'skipped_names': 'C × D، E × F',
            'last_result_at': DateTime.utc(2026, 12, 6, 20, 30),
            'rescore': BigInt.from(3),
          },
        ]),
      });

      final result = await PostgresWeekCrownStore(connection).stateOf(
        week: _week(),
        now: _now,
        postponedAfter: const Duration(hours: 6),
      );

      final state = (result as Ok<WeekCrownState>).value;
      expect(state.fixtures, 9);
      expect(state.waiting, 1);
      expect(state.waitingNames, 'A × B');
      expect(state.skipped, 2);
      expect(state.skippedNames, 'C × D، E × F');
      expect(state.lastResultAt, DateTime.utc(2026, 12, 6, 20, 30));
      expect(state.rescore, 3);
      expect(connection.params.single, {
        'from_at': DateTime.utc(2026, 11, 29, 21),
        'to_at': DateTime.utc(2026, 12, 6, 21),
        'now': _now,
        'postponed_hours': 6,
      });
    });

    test('counts only shown, non-test fixtures of the span', () async {
      final connection = _FakeConnection({});

      await PostgresWeekCrownStore(connection).stateOf(
        week: _week(),
        now: _now,
        postponedAfter: const Duration(hours: 6),
      );

      final sql = connection.sqls.single;
      expect(sql, contains('sch.kickoff_at >= @from_at::timestamptz'));
      expect(sql, contains('sch.kickoff_at < @to_at::timestamptz'));
      expect(sql, contains('sch.hidden_at IS NULL'));
      expect(sql, contains('NOT sch.is_test'));
      // No month's fixtures table: the week is chosen by kickoff alone.
      expect(sql, isNot(contains('season_fixtures')));
      // The points still to score are counted inside the same statement.
      expect(sql, contains("e.entry_kind <> 'streak_bonus'"));
    });

    test('a week with no fixture and no result reads empty', () async {
      final connection = _FakeConnection({
        'WITH fx AS': const Result.ok([
          {
            'fixtures': 0,
            'waiting': 0,
            'waiting_names': null,
            'skipped': 0,
            'skipped_names': null,
            'last_result_at': null,
            'rescore': 0,
          },
        ]),
      });

      final result = await PostgresWeekCrownStore(connection).stateOf(
        week: _week(),
        now: _now,
        postponedAfter: const Duration(hours: 6),
      );

      final state = (result as Ok<WeekCrownState>).value;
      expect(state.fixtures, 0);
      expect(state.lastResultAt, isNull);
      expect(state.waitingNames, isNull);
    });

    test('a row that cannot be read is a transient error', () async {
      final connection = _FakeConnection({
        'WITH fx AS': const Result.ok([
          {'fixtures': 'nine'},
        ]),
      });

      final result = await PostgresWeekCrownStore(connection).stateOf(
        week: _week(),
        now: _now,
        postponedAfter: const Duration(hours: 6),
      );

      final error = (result as Err<WeekCrownState>).error;
      expect(error.code, 'week.crown_row_corrupt');
    });

    test('a failed query is returned as it is', () async {
      final connection = _FakeConnection({
        'WITH fx AS': const Result.err(AppError.transient('db.down', 'down')),
      });

      final result = await PostgresWeekCrownStore(connection).stateOf(
        week: _week(),
        now: _now,
        postponedAfter: const Duration(hours: 6),
      );

      expect((result as Err<WeekCrownState>).error.code, 'db.down');
    });
  });

  group('toRescore', () {
    test('lists the fixtures, oldest kickoff first, at most 50', () async {
      final connection = _FakeConnection({
        'FROM competition.fixture_schedules sch': const Result.ok([
          {'fixture_id': 'c4160000-0000-4000-8000-0000000000f1'},
          {'fixture_id': 'c4160000-0000-4000-8000-0000000000f2'},
        ]),
      });

      final result = await PostgresWeekCrownStore(
        connection,
      ).toRescore(_week());

      final ids = (result as Ok<List<FixtureRef>>).value;
      expect(ids.map((f) => f.value), [
        'c4160000-0000-4000-8000-0000000000f1',
        'c4160000-0000-4000-8000-0000000000f2',
      ]);
      expect(connection.params.single, {
        'from_at': DateTime.utc(2026, 11, 29, 21),
        'to_at': DateTime.utc(2026, 12, 6, 21),
      });
      expect(connection.sqls.single, contains('ORDER BY sch.kickoff_at'));
      expect(connection.sqls.single, contains('LIMIT 50'));
    });

    test('a fixture id that is not text is a transient error', () async {
      final connection = _FakeConnection({
        'FROM competition.fixture_schedules sch': const Result.ok([
          {'fixture_id': 7},
        ]),
      });

      final result = await PostgresWeekCrownStore(
        connection,
      ).toRescore(_week());

      expect(
        (result as Err<List<FixtureRef>>).error.code,
        'week.crown_row_corrupt',
      );
    });
  });

  group('resultsWrittenAfter', () {
    test('answers the latest write after the crowning', () async {
      final connection = _FakeConnection({
        'max(greatest(r.created_at, r.updated_at))': Result.ok([
          {'written_at': DateTime.utc(2026, 12, 7, 1)},
        ]),
      });

      final result = await PostgresWeekCrownStore(connection)
          .resultsWrittenAfter(
            week: _week(),
            since: DateTime.utc(2026, 12, 6, 22),
          );

      expect((result as Ok<DateTime?>).value, DateTime.utc(2026, 12, 7, 1));
      expect(connection.params.single, {
        'from_at': DateTime.utc(2026, 11, 29, 21),
        'to_at': DateTime.utc(2026, 12, 6, 21),
        'since': DateTime.utc(2026, 12, 6, 22),
      });
    });

    test('no write after the crowning answers null', () async {
      final connection = _FakeConnection({
        'max(greatest(r.created_at, r.updated_at))': const Result.ok([
          {'written_at': null},
        ]),
      });

      final result = await PostgresWeekCrownStore(connection)
          .resultsWrittenAfter(
            week: _week(),
            since: DateTime.utc(2026, 12, 6, 22),
          );

      expect((result as Ok<DateTime?>).value, isNull);
    });
  });
}
