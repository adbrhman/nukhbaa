/// What a request spent on the database (tmo02): the tally a request carries,
/// and the statements [PostgresConnection] notes on it.
library;

import 'dart:async';

import 'package:infrastructure/src/db/postgres_connection.dart';
import 'package:postgres/postgres.dart' as pg;
import 'package:test/test.dart';

/// A pool that hands out a connection after [wait], or never when [wait]
/// is null. The connection never answers.
final class _Pool implements pg.Pool<void> {
  _Pool({this.wait});

  final Duration? wait;

  @override
  Future<R> withConnection<R>(
    Future<R> Function(pg.Connection connection) fn, {
    pg.ConnectionSettings? settings,
    Object? locality,
  }) async {
    final Duration? delay = wait;
    if (delay == null) return Completer<R>().future;
    await Future<void>.delayed(delay);
    return fn(const _SilentConnection());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A connection whose queries never come back.
final class _SilentConnection implements pg.Connection {
  const _SilentConnection();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #execute
      ? Completer<pg.Result>().future
      : super.noSuchMethod(invocation);
}

void main() {
  group('DbRequestTally', () {
    test('outside a request there is no tally', () {
      expect(DbRequestTally.current, isNull);
    });

    test('statements and transactions add up in the log suffix', () {
      final DbRequestTally tally = DbRequestTally();
      expect(
        tally.logSuffix,
        ' db_stmts=0 db_time=0 db_max=0 db_wait=0 db_tx=0 db_tx_held=0',
      );

      tally
        ..noteStatement(
          const Duration(milliseconds: 120),
          wait: const Duration(milliseconds: 5),
        )
        ..noteStatement(const Duration(milliseconds: 300))
        ..noteTransaction(
          wait: const Duration(milliseconds: 7),
          held: const Duration(milliseconds: 380),
        );

      expect(
        tally.logSuffix,
        ' db_stmts=2 db_time=420 db_max=300 db_wait=12 db_tx=1 '
        'db_tx_held=380',
      );
    });

    test('no field of the suffix can match a search for ms=<5 digits>', () {
      final DbRequestTally tally = DbRequestTally()
        ..noteStatement(const Duration(seconds: 20))
        ..noteTransaction(
          wait: const Duration(seconds: 20),
          held: const Duration(seconds: 20),
        );

      expect(RegExp(r'ms=\d{5}').hasMatch(tally.logSuffix), isFalse);
    });

    test('the tally stays reachable after an await', () async {
      final DbRequestTally tally = DbRequestTally();

      await tally.run(() async {
        expect(DbRequestTally.current, same(tally));
        await Future<void>.delayed(Duration.zero);
        expect(DbRequestTally.current, same(tally));
      });

      expect(DbRequestTally.current, isNull);
    });
  });

  group('PostgresConnection.query notes its statement', () {
    const Duration timeout = Duration(milliseconds: 200);

    test('a statement that got a connection and then stalled', () async {
      final PostgresConnection db = PostgresConnection.withPoolForTest(
        _Pool(wait: const Duration(milliseconds: 60)),
        timeout: timeout,
      );
      final DbRequestTally tally = DbRequestTally();

      await tally.run(() => db.query('select 1'));

      expect(tally.statements, 1);
      expect(tally.connectionWait.inMilliseconds, greaterThanOrEqualTo(50));
      expect(tally.statementTime.inMilliseconds, greaterThanOrEqualTo(100));
      expect(tally.transactions, 0);
    });

    test(
      'a statement that never got a connection waited all its time',
      () async {
        final PostgresConnection db = PostgresConnection.withPoolForTest(
          _Pool(),
          timeout: timeout,
        );
        final DbRequestTally tally = DbRequestTally();

        await tally.run(() => db.query('select 1'));

        expect(tally.statements, 1);
        expect(tally.statementTime, Duration.zero);
        expect(tally.connectionWait.inMilliseconds, greaterThanOrEqualTo(150));
      },
    );

    test('a query made outside a request is not noted anywhere', () async {
      final PostgresConnection db = PostgresConnection.withPoolForTest(
        _Pool(wait: Duration.zero),
        timeout: timeout,
      );

      await db.query('select 1');

      expect(DbRequestTally.current, isNull);
    });
  });
}
