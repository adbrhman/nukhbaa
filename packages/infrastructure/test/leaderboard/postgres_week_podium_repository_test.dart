import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/leaderboard/postgres_week_podium_repository.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// Answers each statement by the first [answers] key its SQL contains.
final class _FakeConnection implements PostgresConnection {
  _FakeConnection(this.answers);

  final Map<String, Result<List<Map<String, dynamic>>>> answers;
  final List<String> sqls = [];
  final List<Map<String, Object?>> params = [];
  int transactions = 0;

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
  ) async {
    transactions++;
    return action(this);
  }

  @override
  Future<void> close() async {}
}

const _sara = UserId('00000000-0000-4000-8231-000000000002');
const _omar = UserId('00000000-0000-4000-8231-000000000003');
const _owner = UserId('00000000-0000-4000-8231-0000000000aa');

WeekWindow _week() =>
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

const _places = [
  PodiumPlaceToSet(
    place: 2,
    userId: _sara,
    points: 19,
    exactCount: 2,
    decidedCount: 9,
  ),
  PodiumPlaceToSet(
    place: 3,
    userId: _omar,
    points: 17,
    exactCount: 1,
    decidedCount: 9,
  ),
];

Map<String, dynamic> _row({int place = 2, String week = '2026-11-30'}) => {
  'week_start': week,
  'place': place,
  'user_id': '00000000-0000-4000-8231-000000000002',
  'display_name': 'Sara',
  'points': 19,
  'exact_count': 2,
  'decided_count': 9,
  'photo_updated_at': DateTime.utc(2026, 12, 7, 10),
  'avatar_updated_at': null,
};

/// Hermetic tests of the row mapping and the statements' shape. The SQL
/// itself has not been run against Postgres: the migration (0231) is applied
/// by hand before the server is deployed.
void main() {
  test('a podium is read by place, standing places only', () async {
    final connection = _FakeConnection({
      'FROM competition.week_podium p': Result.ok([_row(), _row(place: 3)]),
    });

    final result = await PostgresWeekPodiumRepository(connection).of(_week());

    final places = (result as Ok<List<WeekPodiumPlace>>).value;
    expect(places.map((p) => p.place), [2, 3]);
    expect(places.first.week.key, '2026-11-30');
    expect(places.first.displayName, 'Sara');
    expect(places.first.points, 19);
    expect(places.first.photoUpdatedAt, DateTime.utc(2026, 12, 7, 10));
    expect(places.first.avatarUpdatedAt, isNull);
    expect(connection.params.single['week_start'], '2026-11-30');
    // The archive is never the podium.
    expect(connection.sqls.single, contains('superseded_at IS NULL'));
    expect(connection.sqls.single, contains('ORDER BY p.place'));
  });

  test('the list is newest week first and standing only', () async {
    final connection = _FakeConnection({});

    final result = await PostgresWeekPodiumRepository(
      connection,
    ).list(limit: 30);

    expect(result, isA<Ok<List<WeekPodiumPlace>>>());
    expect(connection.sqls.single, contains('superseded_at IS NULL'));
    expect(connection.sqls.single, contains('ORDER BY p.week_start DESC'));
    expect(connection.params.single['limit'], 30);
  });

  test(
    'a row with no week or a week that is not a Monday is corrupt',
    () async {
      for (final week in <Object?>[null, '2026-12-01']) {
        final row = _row()..['week_start'] = week;

        final result = await PostgresWeekPodiumRepository(
          _FakeConnection({
            'FROM competition.week_podium p': Result.ok([row]),
          }),
        ).of(_week());

        expect(
          (result as Err<List<WeekPodiumPlace>>).error.code,
          'week.row_corrupt',
          reason: '$week',
        );
      }
    },
  );

  test('setting writes every place in one transaction', () async {
    final connection = _FakeConnection({});

    final result = await PostgresWeekPodiumRepository(connection).set(
      week: _week(),
      places: _places,
      setBy: _owner,
      setAt: DateTime.utc(2026, 12, 7, 9),
    );

    expect(result, isA<Ok<void>>());
    expect(connection.transactions, 1);
    expect(connection.sqls, hasLength(2));
    expect(connection.sqls, everyElement(contains('INSERT INTO')));
    expect(connection.params.first['place'], 2);
    expect(connection.params.first['user_id'], _sara.value);
    expect(connection.params.last['place'], 3);
    expect(connection.params.last['decided_count'], 9);
    expect(connection.params.last['set_by'], _owner.value);
    expect(connection.params.last['set_at'], DateTime.utc(2026, 12, 7, 9));
    expect(connection.params.last['week_start'], '2026-11-30');
  });

  test('a refused place fails the whole podium', () async {
    final connection = _FakeConnection({
      'INSERT INTO competition.week_podium': const Result.err(
        AppError.transient('db.query_failed', 'down'),
      ),
    });

    final result = await PostgresWeekPodiumRepository(connection).set(
      week: _week(),
      places: _places,
      setBy: _owner,
      setAt: DateTime.utc(2026, 12, 7, 9),
    );

    expect(result, isA<Err<void>>());
    // Stopped at the first place; the transaction is rolled back with it.
    expect(connection.sqls, hasLength(1));
  });

  test('replacing archives the standing places, then sets the new', () async {
    final connection = _FakeConnection({});

    final result = await PostgresWeekPodiumRepository(connection).replace(
      week: _week(),
      places: _places,
      replacedBy: _owner,
      replacedAt: DateTime.utc(2026, 12, 7, 11),
    );

    expect(result, isA<Ok<void>>());
    expect(connection.transactions, 1);
    expect(connection.sqls, hasLength(3));
    // The order is the rule: one standing place per week and per player.
    expect(connection.sqls.first, contains('UPDATE competition.week_podium'));
    expect(connection.sqls.first, contains('superseded_at IS NULL'));
    expect(connection.sqls[1], contains('INSERT INTO'));
    expect(connection.sqls[2], contains('INSERT INTO'));
    expect(connection.params.first['superseded_by'], _owner.value);
    expect(
      connection.params.first['superseded_at'],
      DateTime.utc(2026, 12, 7, 11),
    );
    expect(connection.params[1]['set_at'], DateTime.utc(2026, 12, 7, 11));
  });

  test('a week with no podium yet is just set by replacing', () async {
    final connection = _FakeConnection({});

    final result = await PostgresWeekPodiumRepository(connection).replace(
      week: _week(),
      places: const [],
      replacedBy: _owner,
      replacedAt: DateTime.utc(2026, 12, 7, 11),
    );

    // Nothing to archive and nothing to set is the vacated podium: one
    // statement, no error.
    expect(result, isA<Ok<void>>());
    expect(connection.sqls, hasLength(1));
  });

  test('a failed archive stops before any new place', () async {
    final connection = _FakeConnection({
      'UPDATE competition.week_podium': const Result.err(
        AppError.transient('db.query_failed', 'down'),
      ),
    });

    final result = await PostgresWeekPodiumRepository(connection).replace(
      week: _week(),
      places: _places,
      replacedBy: _owner,
      replacedAt: DateTime.utc(2026, 12, 7, 11),
    );

    expect(result, isA<Err<void>>());
    expect(connection.sqls, hasLength(1));
  });

  test('every constraint of the podium is one refusal, others are not', () {
    for (final name in const [
      'week_podium_place_active_idx',
      'week_podium_user_active_idx',
      'week_podium_after_crowning',
      'week_podium_not_champion',
      'week_podium_played',
      'week_podium_born_active',
    ]) {
      final error = PostgresWeekPodiumRepository.refusalOf(name);
      expect(error, isNotNull, reason: name);
      expect(error!.code, 'week.podium_refused', reason: name);
      expect(error.kind, ErrorKind.invariant, reason: name);
    }
    expect(PostgresWeekPodiumRepository.refusalOf(''), isNull);
    expect(
      PostgresWeekPodiumRepository.refusalOf('week_champions_played'),
      isNull,
    );
    expect(
      PostgresWeekPodiumRepository.refusalOf('month_podium_place_range'),
      isNull,
    );
  });
}
