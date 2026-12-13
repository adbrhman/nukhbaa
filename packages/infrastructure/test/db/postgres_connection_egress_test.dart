/// What `PostgresConnection` files in the egress tally (egr02b): the rows and
/// estimated bytes of each statement, under the key of the request that ran
/// it, through the same `query` and `runInTransaction` the adapters call.
library;

import 'dart:async';
import 'dart:collection';

import 'package:infrastructure/src/db/db_egress_tally.dart';
import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' as pg;
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// A result row that hands out its columns the way the driver's does.
final class _Row extends ListBase<Object?> implements pg.ResultRow {
  _Row(this.columns);

  final Map<String, Object?> columns;

  @override
  int get length => columns.length;

  @override
  set length(int newLength) => throw UnsupportedError('read only');

  @override
  Object? operator [](int index) => columns.values.elementAt(index);

  @override
  void operator []=(int index, Object? value) =>
      throw UnsupportedError('read only');

  @override
  Map<String, dynamic> toColumnMap() => columns;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The rows a statement answers with.
final class _Rows extends ListBase<pg.ResultRow> implements pg.Result {
  _Rows(this._rows);

  final List<pg.ResultRow> _rows;

  @override
  int get length => _rows.length;

  @override
  set length(int newLength) => throw UnsupportedError('read only');

  @override
  pg.ResultRow operator [](int index) => _rows[index];

  @override
  void operator []=(int index, pg.ResultRow value) =>
      throw UnsupportedError('read only');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

pg.Result _result(List<Map<String, Object?>> rows) => _Rows(<pg.ResultRow>[
  for (final Map<String, Object?> row in rows) _Row(row),
]);

/// Answers a statement with [answer], or never when it is null.
Future<pg.Result> _answer(pg.Result? answer) => answer == null
    ? Completer<pg.Result>().future
    : Future<pg.Result>.value(answer);

final class _Connection implements pg.Connection {
  _Connection(this.answer);

  final pg.Result? answer;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #execute
      ? _answer(answer)
      : super.noSuchMethod(invocation);
}

final class _Tx implements pg.TxSession {
  _Tx(this.answer);

  final pg.Result? answer;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #execute
      ? _answer(answer)
      : super.noSuchMethod(invocation);
}

final class _Pool implements pg.Pool<void> {
  _Pool(this.answer);

  final pg.Result? answer;

  @override
  Future<R> withConnection<R>(
    Future<R> Function(pg.Connection connection) fn, {
    pg.ConnectionSettings? settings,
    Object? locality,
  }) => fn(_Connection(answer));

  @override
  Future<R> runTx<R>(
    Future<R> Function(pg.TxSession session) fn, {
    pg.TransactionSettings? settings,
    Object? locality,
  }) => fn(_Tx(answer));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PostgresConnection _db(
  pg.Result? answer, {
  Duration timeout = const Duration(seconds: 5),
}) => PostgresConnection.withPoolForTest(_Pool(answer), timeout: timeout);

/// A value the estimate cannot size.
final class _Unsizable {
  @override
  String toString() => throw StateError('no text');
}

void main() {
  const String sql = 'select a, b from t where id = @id limit 10';
  // 3 + 8 for the first row, 2 + 0 for the second.
  final List<Map<String, Object?>> two = <Map<String, Object?>>[
    <String, Object?>{'participant_id': 'abc', 'total_points': 12},
    <String, Object?>{'participant_id': 'de', 'total_points': null},
  ];

  late DbEgressTally egress;

  setUp(() {
    egress = DbEgressTally();
    DbRequestTally.egress = egress;
  });

  tearDown(() {
    DbRequestTally.egress = null;
  });

  group('PostgresConnection.query', () {
    test(
      'files its rows and bytes under the request and the statement',
      () async {
        final DbRequestTally tally = DbRequestTally(
          route: 'GET /seasons/:n/live',
        );

        final Result<List<Map<String, dynamic>>> result = await tally.run(
          () => _db(
            _result(two),
          ).query(sql, parameters: <String, Object?>{'id': 1}),
        );

        expect((result as Ok<List<Map<String, dynamic>>>).value, hasLength(2));
        final DbEgressEntry entry = egress.drain().entries.single;
        expect(entry.key, 'GET /seasons/:n/live');
        expect(
          entry.statement,
          matches(
            RegExp(
              r'^select a, b from t where id = @id limit :n #[0-9a-f]{8}$',
            ),
          ),
        );
        expect(entry.calls, 1);
        expect(entry.rows, 2);
        expect(entry.bytes, 13);
        expect(tally.rows, 2);
        expect(tally.bytes, 13);
      },
    );

    test('one statement with other numbers is one key', () async {
      final PostgresConnection db = _db(_result(two));

      await DbRequestTally(route: 'GET /a').run(() async {
        await db.query('select a from t limit 10');
        await db.query('select a from t limit 20');
        await db.query('select a from t limit 10 offset 5');
      });

      final List<int> calls =
          egress
              .drain()
              .entries
              .map((DbEgressEntry entry) => entry.calls)
              .toList()
            ..sort();
      expect(calls, <int>[1, 2]);
    });

    test('two statements that begin alike stay two keys', () async {
      final PostgresConnection db = _db(_result(two));
      final String head = 'select ${'column_name, ' * 8}';

      await db.query('${head}a from t');
      await db.query('${head}b from t');

      final List<DbEgressEntry> entries = egress.drain().entries;
      expect(entries, hasLength(2));
      for (final DbEgressEntry entry in entries) {
        // 70 characters, a space, `#` and the 8-digit hash.
        expect(entry.statement, hasLength(80));
      }
    });

    test('outside a request it is filed under no-request', () async {
      await _db(_result(two)).query(sql);

      expect(egress.drain().entries.single.key, DbRequestTally.noRoute);
    });

    test('a statement that failed read nothing', () async {
      final DbRequestTally tally = DbRequestTally(route: 'GET /a');

      final Result<List<Map<String, dynamic>>> result = await tally.run(
        () => _db(null, timeout: const Duration(milliseconds: 100)).query(sql),
      );

      expect(result, isA<Err<List<Map<String, dynamic>>>>());
      expect(egress.drain().entries, isEmpty);
      expect(tally.rows, 0);
      expect(tally.statements, 1);
    });

    test('a value it cannot size does not fail the read', () async {
      final DbRequestTally tally = DbRequestTally(route: 'GET /a');

      final Result<List<Map<String, dynamic>>> result = await tally.run(
        () => _db(
          _result(<Map<String, Object?>>[
            <String, Object?>{'x': _Unsizable()},
          ]),
        ).query(sql),
      );

      expect((result as Ok<List<Map<String, dynamic>>>).value, hasLength(1));
      expect(egress.drain().entries, isEmpty);
      expect(tally.statements, 1);
    });

    test('off, nothing is sized and nothing is noted', () async {
      DbRequestTally.egress = null;
      final DbRequestTally tally = DbRequestTally(route: 'GET /a');

      final Result<List<Map<String, dynamic>>> result = await tally.run(
        () => _db(_result(two)).query(sql),
      );

      expect((result as Ok<List<Map<String, dynamic>>>).value, hasLength(2));
      expect(egress.drain().entries, isEmpty);
      expect(tally.rows, 0);
      expect(tally.bytes, 0);
    });
  });

  group('PostgresConnection.runInTransaction', () {
    test('files each statement of the transaction under the request', () async {
      final DbRequestTally tally = DbRequestTally(route: 'POST /predictions');

      final Result<int> result = await tally.run(
        () => _db(_result(two)).runInTransaction<int>((DbExecutor tx) async {
          await tx.query(sql);
          await tx.query(sql);
          return const Result.ok(1);
        }),
      );

      expect((result as Ok<int>).value, 1);
      final DbEgressEntry entry = egress.drain().entries.single;
      expect(entry.key, 'POST /predictions');
      expect(entry.calls, 2);
      expect(entry.rows, 4);
      expect(entry.bytes, 26);
      expect(tally.rows, 4);
      expect(tally.bytes, 26);
    });
  });

  group('DbRequestTally.logSuffix', () {
    test('on, it ends with the rows and kilobytes; off, it is the old one', () {
      final DbRequestTally tally = DbRequestTally()
        ..noteRead(rows: 3, bytes: 2048);

      expect(tally.logSuffix, endsWith(' db_rows=3 db_kb=2.0'));

      DbRequestTally.egress = null;

      expect(
        tally.logSuffix,
        ' db_stmts=0 db_time=0 db_max=0 db_wait=0 db_tx=0 db_tx_held=0',
      );
    });
  });
}
