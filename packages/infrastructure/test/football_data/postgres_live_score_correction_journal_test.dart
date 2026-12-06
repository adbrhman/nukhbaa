import 'dart:async';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:infrastructure/src/football_data/postgres_live_score_correction_journal.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _fixture = 'f1000000-0000-0000-0000-000000000018';
const _admin = UserId('5e5e5e5e-0000-4000-8000-0000000001c1');

final _setAt = DateTime.utc(2026, 10, 18, 16, 2);

/// Answers each query in turn from [_answers]; the first one waits for
/// [gate] when it is given.
final class _Connection implements PostgresConnection {
  _Connection(this._answers, {this.gate});

  final List<Result<List<Map<String, dynamic>>>> _answers;
  final Completer<void>? gate;
  final List<String> sql = <String>[];
  final List<Map<String, Object?>> parameters = <Map<String, Object?>>[];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    final first = this.sql.isEmpty;
    this.sql.add(sql);
    this.parameters.add(parameters);
    if (first && gate != null) {
      await gate!.future;
    }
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

final _correction = LiveScoreCorrection(
  homeGoals: 2,
  awayGoals: 1,
  baseHomeGoals: 2,
  baseAwayGoals: 2,
  setAt: _setAt,
);

/// hard03b: the adapter the composition root wires for the admins'
/// corrections of running scores (table 0232).
void main() {
  test('a set appends one row with the four figures, the admin and when '
      'it was made', () async {
    final connection = _Connection([const Result.ok([])]);

    final result = await PostgresLiveScoreCorrectionJournal(
      connection,
    ).recordSet(fixtureId: _fixture, actor: _admin, correction: _correction);

    expect(result.isOk, isTrue);
    expect(
      connection.sql.single,
      contains('INSERT INTO football_data.live_score_corrections'),
    );
    expect(connection.sql.single, contains("'set'"));
    expect(connection.parameters.single, {
      'fixture': _fixture,
      'home': 2,
      'away': 1,
      'base_home': 2,
      'base_away': 2,
      'actor': _admin.value,
      'at': '2026-10-18T16:02:00.000Z',
    });
  });

  test('a clear appends one row with no figures', () async {
    final connection = _Connection([const Result.ok([])]);

    final result = await PostgresLiveScoreCorrectionJournal(
      connection,
    ).recordClear(fixtureId: _fixture, actor: _admin, at: _setAt);

    expect(result.isOk, isTrue);
    expect(connection.sql.single, contains("'clear'"));
    expect(connection.sql.single, isNot(contains('home_goals')));
    expect(connection.parameters.single, {
      'fixture': _fixture,
      'actor': _admin.value,
      'at': '2026-10-18T16:02:00.000Z',
    });
  });

  test('writes run in the order they were asked, even when the first is '
      'slow', () async {
    final gate = Completer<void>();
    final connection = _Connection([
      const Result.ok([]),
      const Result.ok([]),
    ], gate: gate);
    final journal = PostgresLiveScoreCorrectionJournal(connection);

    final set = journal.recordSet(
      fixtureId: _fixture,
      actor: _admin,
      correction: _correction,
    );
    final clear = journal.recordClear(
      fixtureId: _fixture,
      actor: _admin,
      at: _setAt,
    );
    await Future<void>.delayed(Duration.zero);
    expect(connection.sql, hasLength(1));

    gate.complete();
    await Future.wait([set, clear]);

    expect(connection.sql, hasLength(2));
    expect(connection.sql[0], contains("'set'"));
    expect(connection.sql[1], contains("'clear'"));
  });

  test('a failed write is returned, and the next one still runs', () async {
    final connection = _Connection([
      const Result.err(AppError.transient('db.unreachable', 'down')),
      const Result.ok([]),
    ]);
    final journal = PostgresLiveScoreCorrectionJournal(connection);

    final first = await journal.recordSet(
      fixtureId: _fixture,
      actor: _admin,
      correction: _correction,
    );
    final second = await journal.recordClear(
      fixtureId: _fixture,
      actor: _admin,
      at: _setAt,
    );

    expect((first as Err<void>).error.code, 'db.unreachable');
    expect(second.isOk, isTrue);
  });

  test('the standing corrections are read back by fixture', () async {
    final connection = _Connection([
      Result.ok([
        {
          'fixture_id': _fixture,
          'home_goals': 2,
          'away_goals': 1,
          'base_home_goals': 2,
          'base_away_goals': 2,
          'corrected_at': _setAt,
        },
      ]),
    ]);
    final since = _setAt.subtract(const Duration(hours: 30));

    final result = await PostgresLiveScoreCorrectionJournal(
      connection,
    ).standing(since: since);

    final found = (result as Ok<Map<String, LiveScoreCorrection>>).value;
    final correction = found[_fixture]!;
    expect(
      (
        correction.homeGoals,
        correction.awayGoals,
        correction.baseHomeGoals,
        correction.baseAwayGoals,
        correction.setAt,
      ),
      (2, 1, 2, 2, _setAt),
    );
    expect(connection.sql.single, contains("WHERE latest.action = 'set'"));
    expect(connection.parameters.single, {'since': '2026-10-17T10:02:00.000Z'});
  });

  test('a row with a missing figure is a corrupt row, not a guess', () async {
    final connection = _Connection([
      Result.ok([
        {
          'fixture_id': _fixture,
          'home_goals': 2,
          'away_goals': null,
          'base_home_goals': 2,
          'base_away_goals': 2,
          'corrected_at': _setAt,
        },
      ]),
    ]);

    final result = await PostgresLiveScoreCorrectionJournal(
      connection,
    ).standing(since: _setAt);

    expect(
      (result as Err<Map<String, LiveScoreCorrection>>).error.code,
      'football_data.correction_row_corrupt',
    );
  });

  test('a read that fails is returned as it is', () async {
    final connection = _Connection([
      const Result.err(AppError.transient('db.unreachable', 'down')),
    ]);

    final result = await PostgresLiveScoreCorrectionJournal(
      connection,
    ).standing(since: _setAt);

    expect(result.isErr, isTrue);
  });
}
