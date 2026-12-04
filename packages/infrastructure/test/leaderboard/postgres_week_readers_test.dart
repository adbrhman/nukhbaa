import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/leaderboard/postgres_week_readers.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _fixtureId = 'ffffffff-0000-0000-0000-000000000001';
const _fixtureId2 = 'ffffffff-0000-0000-0000-000000000002';
const _userId = 'cccccccc-cccc-cccc-cccc-cccccccccccc';
const _participantId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

// The week of Monday 2026-11-30 in Riyadh: Sunday 21:00 UTC to the next one.
final _from = DateTime.utc(2026, 11, 29, 21);
final _to = DateTime.utc(2026, 12, 6, 21);

final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this._responses);

  final List<Result<List<Map<String, dynamic>>>> _responses;
  int _index = 0;

  final List<String> sqls = [];
  final List<Map<String, Object?>> parameters = [];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    sqls.add(sql);
    this.parameters.add(parameters);
    final response =
        _responses[_index < _responses.length ? _index : _responses.length - 1];
    _index++;
    return response;
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) async => action(this);

  @override
  Future<void> close() async {}
}

_FakeConnection _rows(List<Map<String, dynamic>> rows) =>
    _FakeConnection([Result.ok(rows)]);

_FakeConnection _fails() => _FakeConnection([
  const Result.err(
    AppError.transient('db.query_failed', 'Database query failed'),
  ),
]);

Map<String, dynamic> _totalsRow({
  String userId = _userId,
  String participantId = _participantId,
  int points = 17,
  int scored = 4,
  int exact = 1,
  int decided = 3,
  int outcome = 1,
  Object? joinedAt,
}) => {
  'user_id': userId,
  'participant_id': participantId,
  'total_points': BigInt.from(points),
  'fixtures_scored': BigInt.from(scored),
  'exact_count': BigInt.from(exact),
  'decided_count': BigInt.from(decided),
  'outcome_count': BigInt.from(outcome),
  'joined_at': joinedAt,
};

void main() {
  group('PostgresWeekFixtureReader', () {
    test('an empty or inverted span does not query the database', () async {
      final conn = _rows(const []);
      final reader = PostgresWeekFixtureReader(conn);

      final same = await reader.fixturesBetween(fromAt: _from, toAt: _from);
      final inverted = await reader.fixturesBetween(fromAt: _to, toAt: _from);

      expect((same as Ok<List<FixtureRef>>).value, isEmpty);
      expect((inverted as Ok<List<FixtureRef>>).value, isEmpty);
      expect(conn.sqls, isEmpty);
    });

    test('reads the fixtures of the span in the order stored', () async {
      final conn = _rows([
        {'fixture_id': _fixtureId},
        {'fixture_id': _fixtureId2},
      ]);

      final result = await PostgresWeekFixtureReader(
        conn,
      ).fixturesBetween(fromAt: _from, toAt: _to);

      final fixtures = (result as Ok<List<FixtureRef>>).value;
      expect(fixtures.map((fixture) => fixture.value), [
        _fixtureId,
        _fixtureId2,
      ]);
      expect(conn.parameters.single, {'from_at': _from, 'to_at': _to});
    });

    test('asks for a half-open span and leaves hidden and test out', () async {
      final conn = _rows(const []);

      await PostgresWeekFixtureReader(
        conn,
      ).fixturesBetween(fromAt: _from, toAt: _to);

      final sql = conn.sqls.single;
      expect(sql, contains('FROM competition.fixture_schedules'));
      expect(sql, contains('sch.kickoff_at >= @from_at'));
      expect(sql, contains('sch.kickoff_at < @to_at'));
      expect(sql, contains('sch.hidden_at IS NULL'));
      expect(sql, contains('NOT sch.is_test'));
      expect(sql, contains('ORDER BY sch.kickoff_at'));
    });

    test('sends the bounds as UTC instants', () async {
      final conn = _rows(const []);

      await PostgresWeekFixtureReader(conn).fixturesBetween(
        fromAt: DateTime(2026, 11, 30),
        toAt: DateTime(2026, 12, 7),
      );

      final sent = conn.parameters.single;
      expect((sent['from_at']! as DateTime).isUtc, isTrue);
      expect((sent['to_at']! as DateTime).isUtc, isTrue);
    });

    test('a malformed fixture id is a corrupt row', () async {
      final result = await PostgresWeekFixtureReader(
        _rows([
          {'fixture_id': 'not-a-uuid'},
        ]),
      ).fixturesBetween(fromAt: _from, toAt: _to);

      expect(result, isA<Err<List<FixtureRef>>>());
      expect(
        (result as Err<List<FixtureRef>>).error.code,
        'leaderboard.row_corrupt',
      );
    });

    test('passes a transient query failure through unchanged', () async {
      final result = await PostgresWeekFixtureReader(
        _fails(),
      ).fixturesBetween(fromAt: _from, toAt: _to);

      expect(result, isA<Err<List<FixtureRef>>>());
      expect((result as Err<List<FixtureRef>>).error.code, 'db.query_failed');
    });
  });

  group('PostgresWeekTotalsReader', () {
    test('an empty fixture set does not query the database', () async {
      final conn = _rows(const []);

      final result = await PostgresWeekTotalsReader(
        conn,
      ).totalsByUser(const []);

      expect((result as Ok<List<WeekPlayerTotals>>).value, isEmpty);
      expect(conn.sqls, isEmpty);
    });

    test('reads one line per player with the counters', () async {
      final conn = _rows([_totalsRow()]);

      final result = await PostgresWeekTotalsReader(
        conn,
      ).totalsByUser(const [FixtureRef(_fixtureId), FixtureRef(_fixtureId2)]);

      final totals = (result as Ok<List<WeekPlayerTotals>>).value;
      expect(totals.single.userId, const UserId(_userId));
      expect(totals.single.participantId, const ParticipantId(_participantId));
      expect(totals.single.totalPoints, 17);
      expect(totals.single.fixturesScored, 4);
      expect(totals.single.exactCount, 1);
      expect(totals.single.decidedCount, 3);
      expect(totals.single.outcomeCount, 1);
      expect(totals.single.joinedAt, isNull);
      expect(conn.parameters.single, {
        'fixture_ids': [_fixtureId, _fixtureId2],
      });
    });

    test('reads the account age as UTC from a time or a string', () async {
      final fromTime = await PostgresWeekTotalsReader(
        _rows([_totalsRow(joinedAt: DateTime.utc(2026, 10, 1, 6, 30))]),
      ).totalsByUser(const [FixtureRef(_fixtureId)]);
      final fromText = await PostgresWeekTotalsReader(
        _rows([_totalsRow(joinedAt: '2026-10-01T06:30:00Z')]),
      ).totalsByUser(const [FixtureRef(_fixtureId)]);

      expect(
        (fromTime as Ok<List<WeekPlayerTotals>>).value.single.joinedAt,
        DateTime.utc(2026, 10, 1, 6, 30),
      );
      expect(
        (fromText as Ok<List<WeekPlayerTotals>>).value.single.joinedAt,
        DateTime.utc(2026, 10, 1, 6, 30),
      );
    });

    test('keeps the rows in the order the database returned', () async {
      final conn = _rows([
        _totalsRow(points: 11),
        _totalsRow(
          userId: 'dddddddd-dddd-dddd-dddd-dddddddddddd',
          participantId: 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
          points: 9,
        ),
      ]);

      final result = await PostgresWeekTotalsReader(
        conn,
      ).totalsByUser(const [FixtureRef(_fixtureId)]);

      final totals = (result as Ok<List<WeekPlayerTotals>>).value;
      expect(totals[0].totalPoints, 11);
      expect(totals[1].totalPoints, 9);
    });

    test('sums by player, off-board accounts and fixtures left out', () async {
      final conn = _rows(const []);

      await PostgresWeekTotalsReader(
        conn,
      ).totalsByUser(const [FixtureRef(_fixtureId)]);

      final sql = conn.sqls.single;
      expect(sql, contains('FROM scoring.fixture_scores'));
      expect(sql, contains('GROUP BY p.user_id'));
      expect(sql, isNot(contains('GROUP BY fs.participant_id')));
      expect(sql, contains("u.status <> 'suspended'"));
      expect(sql, contains('u.hidden_at IS NULL'));
      expect(sql, contains('sch.hidden_at IS NOT NULL OR sch.is_test'));
      expect(sql, contains("sc.grade = 'correct_outcome'"));
      expect(sql, contains('u.created_at AS joined_at'));
      expect(sql, contains('ORDER BY s.created_at DESC'));
      expect(sql, isNot(contains('streak_bonus')));
      expect(sql, isNot(contains('referral')));
    });

    test('a malformed user or participant id is a corrupt row', () async {
      final badUser = await PostgresWeekTotalsReader(
        _rows([_totalsRow(userId: 'nope')]),
      ).totalsByUser(const [FixtureRef(_fixtureId)]);
      final badParticipant = await PostgresWeekTotalsReader(
        _rows([_totalsRow(participantId: 'nope')]),
      ).totalsByUser(const [FixtureRef(_fixtureId)]);

      expect(
        (badUser as Err<List<WeekPlayerTotals>>).error.code,
        'leaderboard.row_corrupt',
      );
      expect(
        (badParticipant as Err<List<WeekPlayerTotals>>).error.code,
        'leaderboard.row_corrupt',
      );
    });

    test('counters that cannot add up are refused', () async {
      final result = await PostgresWeekTotalsReader(
        _rows([_totalsRow(exact: 3, outcome: 1, decided: 3)]),
      ).totalsByUser(const [FixtureRef(_fixtureId)]);

      expect(result, isA<Err<List<WeekPlayerTotals>>>());
      expect(
        (result as Err<List<WeekPlayerTotals>>).error.code,
        'week_totals.inconsistent',
      );
    });

    test('passes a transient query failure through unchanged', () async {
      final result = await PostgresWeekTotalsReader(
        _fails(),
      ).totalsByUser(const [FixtureRef(_fixtureId)]);

      expect(result, isA<Err<List<WeekPlayerTotals>>>());
      expect(
        (result as Err<List<WeekPlayerTotals>>).error.code,
        'db.query_failed',
      );
    });
  });
}
