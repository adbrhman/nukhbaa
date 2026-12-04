import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/leaderboard/postgres_week_champion_repository.dart';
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

const _ahmad = UserId('00000000-0000-4000-8231-000000000001');
const _sara = UserId('00000000-0000-4000-8231-000000000002');
const _owner = UserId('00000000-0000-4000-8231-0000000000aa');

/// The week of Monday 30 November 2026: it holds the 1st of December.
WeekWindow _week() =>
    (WeekWindow.tryParse('2026-11-30') as Ok<WeekWindow>).value;

Map<String, dynamic> _row({
  String source = 'auto',
  String? reason,
  DateTime? supersededAt,
  String? supersededBy,
  String userId = '00000000-0000-4000-8231-000000000001',
}) => {
  'week_start': '2026-11-30',
  'user_id': userId,
  'display_name': 'Ahmad',
  'points': 21,
  'exact_count': 3,
  'decided_count': 9,
  'source': source,
  'reason': reason,
  'crowned_at': DateTime.utc(2026, 12, 6, 21, 5),
  'crowned_by': '00000000-0000-4000-8231-0000000000aa',
  'superseded_at': supersededAt,
  'superseded_by': supersededBy,
  'photo_updated_at': null,
  'avatar_updated_at': DateTime.utc(2026, 11, 2),
};

const _champion = WeekChampionToCrown(
  userId: _ahmad,
  points: 21,
  exactCount: 3,
  decidedCount: 9,
);

/// Hermetic tests of the row mapping, the statements' shape and the words of
/// the refusals. The SQL itself has not been run against Postgres: the
/// migration (0231) is applied by hand before the server is deployed.
void main() {
  group('reads', () {
    test(
      'the standing champion carries its week, source and figures',
      () async {
        final connection = _FakeConnection({
          'FROM competition.week_champions c': Result.ok([_row()]),
        });

        final result = await PostgresWeekChampionRepository(
          connection,
        ).activeOf(_week());

        final champion = (result as Ok<WeekChampion?>).value!;
        expect(champion.week.key, '2026-11-30');
        expect(champion.userId, _ahmad);
        expect(champion.displayName, 'Ahmad');
        expect(champion.points, 21);
        expect(champion.exactCount, 3);
        expect(champion.decidedCount, 9);
        expect(champion.source, WeekCrownSource.auto);
        expect(champion.reason, isNull);
        expect(champion.crownedAt, DateTime.utc(2026, 12, 6, 21, 5));
        expect(champion.crownedBy, _owner);
        expect(champion.isActive, isTrue);
        expect(champion.avatarUpdatedAt, DateTime.utc(2026, 11, 2));
        expect(connection.params.single['week_start'], '2026-11-30');
      },
    );

    test(
      'the standing champion reads only rows that were not replaced',
      () async {
        final connection = _FakeConnection({});

        final result = await PostgresWeekChampionRepository(
          connection,
        ).activeOf(_week());

        expect((result as Ok<WeekChampion?>).value, isNull);
        expect(connection.sqls.single, contains('superseded_at IS NULL'));
      },
    );

    test('the list reads only standing champions, newest week first', () async {
      final connection = _FakeConnection({});

      final result = await PostgresWeekChampionRepository(
        connection,
      ).list(limit: 20);

      expect(result, isA<Ok<List<WeekChampion>>>());
      expect(connection.sqls.single, contains('superseded_at IS NULL'));
      expect(connection.sqls.single, contains('ORDER BY c.week_start DESC'));
      expect(connection.params.single['limit'], 20);
    });

    test('the history keeps the replaced crowning, oldest first', () async {
      final connection = _FakeConnection({
        'ORDER BY c.crowned_at, c.id': Result.ok([
          _row(
            supersededAt: DateTime.utc(2026, 12, 7, 9),
            supersededBy: _owner.value,
          ),
          _row(
            source: 'owner',
            reason: 'تصحيح نتيجة مباراة',
            userId: _sara.value,
          ),
        ]),
      });

      final result = await PostgresWeekChampionRepository(
        connection,
      ).historyOf(_week());

      final rows = (result as Ok<List<WeekChampion>>).value;
      expect(rows, hasLength(2));
      expect(rows.first.isActive, isFalse);
      expect(rows.first.supersededAt, DateTime.utc(2026, 12, 7, 9));
      expect(rows.first.supersededBy, _owner);
      expect(rows.last.isActive, isTrue);
      expect(rows.last.source, WeekCrownSource.owner);
      expect(rows.last.reason, 'تصحيح نتيجة مباراة');
      // The archive is the point of the read: it must not filter it out.
      expect(connection.sqls.single, isNot(contains('superseded_at IS NULL')));
    });

    test('a row with an unknown source is corrupt, not guessed', () async {
      final result = await PostgresWeekChampionRepository(
        _FakeConnection({
          'FROM competition.week_champions c': Result.ok([
            _row(source: 'robot'),
          ]),
        }),
      ).activeOf(_week());

      expect((result as Err<WeekChampion?>).error.code, 'week.row_corrupt');
    });

    test('a row whose week is not a Monday is corrupt', () async {
      final row = _row()..['week_start'] = '2026-12-01';

      final result = await PostgresWeekChampionRepository(
        _FakeConnection({
          'FROM competition.week_champions c': Result.ok([row]),
        }),
      ).activeOf(_week());

      expect((result as Err<WeekChampion?>).error.code, 'week.row_corrupt');
    });

    test('a failed read is returned as it is', () async {
      const failure = AppError.transient('db.query_failed', 'down');

      final result = await PostgresWeekChampionRepository(
        _FakeConnection({
          'FROM competition.week_champions c': const Result.err(failure),
        }),
      ).historyOf(_week());

      expect((result as Err<List<WeekChampion>>).error, failure);
    });
  });

  group('crowning', () {
    test('an automatic crowning inserts one row with no reason', () async {
      final connection = _FakeConnection({});

      final result = await PostgresWeekChampionRepository(connection).crown(
        week: _week(),
        champion: _champion,
        source: WeekCrownSource.auto,
        crownedBy: _owner,
        crownedAt: DateTime.utc(2026, 12, 6, 21, 5),
      );

      expect(result, isA<Ok<void>>());
      expect(connection.sqls.single, contains('INSERT INTO'));
      final params = connection.params.single;
      expect(params['week_start'], '2026-11-30');
      expect(params['user_id'], _ahmad.value);
      expect(params['source'], 'auto');
      expect(params['reason'], isNull);
      expect(params['points'], 21);
      expect(params['decided_count'], 9);
      expect(params['crowned_by'], _owner.value);
      expect(params['crowned_at'], DateTime.utc(2026, 12, 6, 21, 5));
      // No prize and no referral points: the week has neither.
      expect(params.containsKey('prize'), isFalse);
      expect(params.containsKey('referral_points'), isFalse);
    });

    test('an owner crowning carries its reason', () async {
      final connection = _FakeConnection({});

      await PostgresWeekChampionRepository(connection).crown(
        week: _week(),
        champion: _champion,
        source: WeekCrownSource.owner,
        reason: 'تعادل حسمه المالك',
        crownedBy: _owner,
        crownedAt: DateTime.utc(2026, 12, 7),
      );

      expect(connection.params.single['source'], 'owner');
      expect(connection.params.single['reason'], 'تعادل حسمه المالك');
    });

    test('a failed insert fails the crowning', () async {
      final result =
          await PostgresWeekChampionRepository(
            _FakeConnection({
              'INSERT INTO competition.week_champions': const Result.err(
                AppError.transient('db.query_failed', 'down'),
              ),
            }),
          ).crown(
            week: _week(),
            champion: _champion,
            source: WeekCrownSource.auto,
            crownedBy: _owner,
            crownedAt: DateTime.utc(2026, 12, 6, 21, 5),
          );

      expect(result, isA<Err<void>>());
    });
  });

  group('replacing', () {
    test(
      'archives the standing crowning, then crowns, in one transaction',
      () async {
        final connection = _FakeConnection({
          'UPDATE competition.week_champions': const Result.ok([
            {'id': 7},
          ]),
        });

        final result = await PostgresWeekChampionRepository(connection).replace(
          week: _week(),
          champion: const WeekChampionToCrown(
            userId: _sara,
            points: 21,
            exactCount: 4,
            decidedCount: 9,
          ),
          reason: 'تصحيح نتيجة مباراة',
          replacedBy: _owner,
          replacedAt: DateTime.utc(2026, 12, 7, 9),
        );

        expect(result, isA<Ok<void>>());
        expect(connection.transactions, 1);
        expect(connection.sqls, hasLength(2));
        // The order is the rule: the partial unique index lets one standing row
        // per week exist, so the old one is archived before the new one goes in.
        expect(
          connection.sqls.first,
          contains('UPDATE competition.week_champions'),
        );
        expect(connection.sqls.first, contains('superseded_at IS NULL'));
        expect(connection.sqls.last, contains('INSERT INTO'));
        expect(connection.params.first['superseded_by'], _owner.value);
        expect(
          connection.params.first['superseded_at'],
          DateTime.utc(2026, 12, 7, 9),
        );
        expect(connection.params.last['user_id'], _sara.value);
        expect(connection.params.last['source'], 'owner');
        expect(connection.params.last['reason'], 'تصحيح نتيجة مباراة');
        expect(
          connection.params.last['crowned_at'],
          DateTime.utc(2026, 12, 7, 9),
        );
      },
    );

    test('a week with no standing champion writes nothing', () async {
      final connection = _FakeConnection({});

      final result = await PostgresWeekChampionRepository(connection).replace(
        week: _week(),
        champion: _champion,
        reason: 'سبب',
        replacedBy: _owner,
        replacedAt: DateTime.utc(2026, 12, 7, 9),
      );

      final error = (result as Err<void>).error;
      expect(error.code, 'week.not_crowned');
      expect(error.kind, ErrorKind.invariant);
      expect(connection.sqls, hasLength(1));
      expect(connection.sqls.single, isNot(contains('INSERT INTO')));
    });

    test('a failed archive stops before the new crowning', () async {
      final connection = _FakeConnection({
        'UPDATE competition.week_champions': const Result.err(
          AppError.transient('db.query_failed', 'down'),
        ),
      });

      final result = await PostgresWeekChampionRepository(connection).replace(
        week: _week(),
        champion: _champion,
        reason: 'سبب',
        replacedBy: _owner,
        replacedAt: DateTime.utc(2026, 12, 7, 9),
      );

      expect(result, isA<Err<void>>());
      expect(connection.sqls, hasLength(1));
    });

    test('a failed new crowning fails the whole replacement', () async {
      final connection = _FakeConnection({
        'UPDATE competition.week_champions': const Result.ok([
          {'id': 7},
        ]),
        'INSERT INTO competition.week_champions': const Result.err(
          AppError.transient('db.query_failed', 'down'),
        ),
      });

      final result = await PostgresWeekChampionRepository(connection).replace(
        week: _week(),
        champion: _champion,
        reason: 'سبب',
        replacedBy: _owner,
        replacedAt: DateTime.utc(2026, 12, 7, 9),
      );

      // Both statements ran in the one transaction and the error leaves it:
      // PostgresConnection.runInTransaction rolls back on an Err (its own
      // contract, not proved by this fake), so the archive does not stand
      // without the crowning that replaces it.
      expect(result, isA<Err<void>>());
      expect(connection.transactions, 1);
      expect(connection.sqls, hasLength(2));
    });
  });

  group('pictures', () {
    test('go in as bytea bytes and reach standing places only', () async {
      final connection = _FakeConnection({});

      final result = await PostgresWeekChampionRepository(connection).setPhoto(
        week: _week(),
        user: _ahmad,
        bytes: const [137, 80, 78, 71],
        mime: 'image/png',
        now: DateTime.utc(2026, 12, 7, 10),
      );

      // Nobody stands for this player here: false, not an error.
      expect((result as Ok<bool>).value, isFalse);
      final params = connection.params.single;
      expect(params['bytes'], isA<Uint8List>());
      expect(params['week_start'], '2026-11-30');
      // Both updates (champion and podium) name the standing rows: a
      // superseded row is final to the trigger and would fail the statement.
      final sql = connection.sqls.single;
      expect(
        'superseded_at IS NULL'.allMatches(sql).length,
        2,
        reason: 'one filter for the champion update, one for the podium',
      );
    });

    test('a standing place answers true', () async {
      final result =
          await PostgresWeekChampionRepository(
            _FakeConnection({
              'WITH champion AS': Result.ok([
                {'user_id': _ahmad.value},
              ]),
            }),
          ).setPhoto(
            week: _week(),
            user: _ahmad,
            bytes: const [137, 80, 78, 71],
            mime: 'image/png',
            now: DateTime.utc(2026, 12, 7, 10),
          );

      expect((result as Ok<bool>).value, isTrue);
    });

    test('are read back from standing places; none is null', () async {
      final connection = _FakeConnection({
        'SELECT photo_bytes': Result.ok([
          {
            'photo_bytes': Uint8List.fromList(const [137, 80, 78, 71]),
            'photo_mime': 'image/png',
            'photo_updated_at': DateTime.utc(2026, 12, 7, 10),
          },
        ]),
      });
      final withPhoto = await PostgresWeekChampionRepository(
        connection,
      ).photo(week: _week(), user: _ahmad);

      final stored = (withPhoto as Ok<StoredAvatar?>).value!;
      expect(stored.mime, 'image/png');
      expect(stored.updatedAt, DateTime.utc(2026, 12, 7, 10));
      expect(
        'superseded_at IS NULL'.allMatches(connection.sqls.single).length,
        2,
      );

      final without = await PostgresWeekChampionRepository(
        _FakeConnection({
          'SELECT photo_bytes': const Result.ok([
            {'photo_bytes': null, 'photo_mime': null, 'photo_updated_at': null},
          ]),
        }),
      ).photo(week: _week(), user: _ahmad);
      expect((without as Ok<StoredAvatar?>).value, isNull);

      final stranger = await PostgresWeekChampionRepository(
        _FakeConnection({}),
      ).photo(week: _week(), user: _sara);
      expect((stranger as Ok<StoredAvatar?>).value, isNull);
    });
  });

  group('refusals', () {
    test('each guard of the crowning has its own words', () {
      final cases = <String, (String, ErrorKind)>{
        'week_champions_one_active': (
          'week.already_crowned',
          ErrorKind.invariant,
        ),
        // Two crownings that race meet the unique index, not the guard.
        'week_champions_one_active_idx': (
          'week.already_crowned',
          ErrorKind.invariant,
        ),
        'week_champions_not_on_podium': (
          'week.player_on_podium',
          ErrorKind.invariant,
        ),
        'week_champions_played': (
          'week.player_not_in_week',
          ErrorKind.invariant,
        ),
        'week_champions_started': ('week.crown_too_early', ErrorKind.invariant),
        'week_champions_reason_check': (
          'week.reason_required',
          ErrorKind.validation,
        ),
      };

      for (final entry in cases.entries) {
        final error = PostgresWeekChampionRepository.refusalOf(entry.key);
        expect(error, isNotNull, reason: entry.key);
        expect(error!.code, entry.value.$1, reason: entry.key);
        expect(error.kind, entry.value.$2, reason: entry.key);
        expect(error.message, isNotEmpty, reason: entry.key);
      }
    });

    test('a constraint that is not the crowning\'s is left alone', () {
      expect(PostgresWeekChampionRepository.refusalOf(''), isNull);
      expect(
        PostgresWeekChampionRepository.refusalOf('week_podium_place_range'),
        isNull,
      );
      expect(
        PostgresWeekChampionRepository.refusalOf('month_champions_pkey'),
        isNull,
      );
    });
  });
}
