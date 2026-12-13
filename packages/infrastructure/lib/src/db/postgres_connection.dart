import 'dart:async';
import 'dart:io';

import 'package:infrastructure/src/common/cache_epoch.dart';
import 'package:infrastructure/src/db/db_egress_tally.dart';
import 'package:infrastructure/src/db/postgres_config.dart';
import 'package:infrastructure/src/db/supabase_root_ca.dart';
// `postgres` exports its own `Result` (the query result-row list), which
// collides with our domain-wide `Result<T>` from `shared`. We never reference
// the postgres `Result` type by name here, so hide it to keep `Result`
// unambiguously our `Ok`/`Err` union.
import 'package:postgres/postgres.dart' hide Result;
import 'package:shared/shared.dart';

/// The narrow query surface an adapter needs, satisfied both by the pooled
/// [PostgresConnection] (autocommit — one statement per call) and by a
/// transaction scope handed to [PostgresConnection.runInTransaction] (every
/// statement inside the same transaction, atomically committed or rolled back).
///
/// A repository that must write several statements atomically (e.g. a
/// prediction's parent row plus its child score rows) takes a [DbExecutor] in
/// its write helpers, so the exact same SQL runs either standalone or inside a
/// transaction depending on which executor it is given — without the adapter
/// knowing or caring which. Named parameters are always used (Security ADR §2):
/// no untrusted value is ever concatenated into SQL.
abstract interface class DbExecutor {
  /// Runs a `@named`-parameterized [sql] statement, returning each row as a
  /// column-name map. Never throws — every outcome is a typed [Result]; any
  /// driver failure is surfaced as [ErrorKind.transient].
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters,
  });
}

/// How long any single statement may take before it is abandoned.
///
/// The startup probe was bounded; the statements that follow it were not. A
/// pooler that accepts the connection and then stalls (a blackholed network
/// path, a session stuck behind a lock) left the awaiting request hanging with
/// no limit -- and dart_frog applies no request timeout of its own, so the
/// caller waited forever while a pool connection stayed checked out. Ten
/// seconds is far above any query this service issues and far below the point
/// where a user would still be waiting.
const Duration _statementTimeout = Duration(seconds: 10);

/// How long a transaction may wait for one of the pool's connections before
/// its caller gets an error.
///
/// A statement is bounded ([_statementTimeout]) and so is a plain query, but
/// the wait of `Pool.runTx` for a free connection was not: when the pool is
/// full ("connections in use 8/8, waiting 89", 2026-10-16) a prediction save
/// queues behind the others until the app's own 35 s timeout (96WW), and may
/// then still run for a player who has gone. Past 20 s -- before that
/// timeout, so the app hears an answer -- the call ends with
/// `db.tx_connection_timeout`, and if a connection reaches the transaction
/// later it ends without running the caller's work.
const Duration _transactionConnectionWait = Duration(seconds: 20);

/// What one request spent on the database (tmo02).
///
/// `slowRequestLog` opens one per request, in a [Zone], and puts [logSuffix]
/// on the slow-request line, so a request that took 13 s says whether its
/// time went to many statements, one long one, a wait for a pool connection,
/// or somewhere other than the database. Outside a request (a scheduler, a
/// test) [current] is null and nothing is noted. Only counts and durations
/// are kept: never SQL text, parameters or row values. While the egress
/// tally is on (egr02b) the number of rows read and their estimated size
/// are kept too.
///
/// Statements that run at the same time (`Future.wait`) are summed, so
/// [statementTime] may exceed the request's own duration.
final class DbRequestTally {
  /// Creates an empty tally. [route] is the key the process's egress tally
  /// files the request's statements under (egr02b).
  DbRequestTally({this.route});

  // NK_EGR02B_1
  /// Where the process adds up what every statement reads, per request key
  /// and statement (egr02b). Null is off, and is the default: nothing is
  /// sized, and the slow-request line stays what tmo02 wrote.
  static DbEgressTally? egress;

  /// The key of a statement run outside a request (a scheduler, a test).
  static const String noRoute = '(no-request)';

  static const Symbol _zoneKey = #nukhbaaDbRequestTally;

  /// Who asked: the request's method and hidden path. Null while [egress]
  /// is off.
  final String? route;

  /// The tally of the request this code runs in, if any.
  static DbRequestTally? get current =>
      Zone.current[_zoneKey] as DbRequestTally?;

  /// Statements that finished (answered, failed or timed out), inside a
  /// transaction or not.
  int statements = 0;

  /// The sum of the statements' running time on a connection, without the
  /// wait for one.
  Duration statementTime = Duration.zero;

  /// The longest single statement.
  Duration longestStatement = Duration.zero;

  /// The sum of the waits for a pool connection: a statement's outside a
  /// transaction, and a transaction's until it could begin.
  Duration connectionWait = Duration.zero;

  /// Transactions that ended (committed, rolled back or gave up waiting).
  int transactions = 0;

  /// The sum of the time transactions held their connection after beginning,
  /// with the caller's own work between statements and the commit.
  Duration transactionHeld = Duration.zero;

  // NK_EGR02B_2
  /// Rows the statements returned, counted while [egress] is on.
  int rows = 0;

  /// Their estimated size ([estimateDbRowsBytes]), counted while [egress]
  /// is on.
  int bytes = 0;

  /// Runs [body] inside this tally's zone.
  R run<R>(R Function() body) =>
      runZoned(body, zoneValues: <Object?, Object?>{_zoneKey: this});

  /// Notes one statement that ran for [took] on a connection, after waiting
  /// [wait] for it.
  void noteStatement(Duration took, {Duration wait = Duration.zero}) {
    statements++;
    statementTime += took;
    if (took > longestStatement) longestStatement = took;
    connectionWait += wait;
  }

  /// Notes one transaction that waited [wait] to begin and then held its
  /// connection for [held].
  void noteTransaction({required Duration wait, required Duration held}) {
    transactions++;
    connectionWait += wait;
    transactionHeld += held;
  }

  /// Notes the rows one statement returned and their estimated [bytes].
  void noteRead({required int rows, required int bytes}) {
    this.rows += rows;
    this.bytes += bytes;
  }

  /// The tail of a slow-request line, durations in milliseconds. No field
  /// name ends in `ms`, so a search for `ms=\d{5}` still finds only the
  /// request's own time. While [egress] is on it ends with the rows the
  /// request read and their estimated size in kilobytes (egr02b).
  String get logSuffix {
    final String base =
        ' db_stmts=$statements db_time=${statementTime.inMilliseconds} '
        'db_max=${longestStatement.inMilliseconds} '
        'db_wait=${connectionWait.inMilliseconds} db_tx=$transactions '
        'db_tx_held=${transactionHeld.inMilliseconds}';
    // NK_EGR02B_3
    if (egress == null) return base;
    return '$base db_rows=$rows db_kb=${(bytes / 1024).toStringAsFixed(1)}';
  }
}

/// Owns the lifecycle of the Postgres connection pool.
///
/// A single instance is created at the composition root and shared across
/// requests; the backend is stateless (Platform ADR, Section 1) with all
/// state in Postgres.
///
/// API verified against `postgres` 3.5.x on pub.dev (2026-07-08):
///   * `Pool.withEndpoints(List<Endpoint>, {PoolSettings? settings})`
///   * `PoolSettings({int? maxConnectionCount, SslMode? sslMode, ...})`
///   * `Session.execute(Object query, ...)` returns a `Result`, which is a
///     `List<ResultRow>`, so `.isNotEmpty` is valid.
///
/// This class is intentionally *implementable* (a plain `class`, not `final`):
/// the driver's own `ServerException` has no public constructor, so the only way
/// to exercise an adapter's row-mapping and error-passthrough branches
/// hermetically is to substitute a fake `PostgresConnection` that returns canned
/// [Result]s from [query] (Coding Standards §6: adapters tested against fakes).
/// The `postgres` [Pool] is still private, so no fake can reach the real driver.
class PostgresConnection implements DbExecutor {
  PostgresConnection._(
    this._pool, {
    Duration timeout = _statementTimeout,
    int maxConnections = PostgresConfig.defaultPoolSize,
    Duration connectionWait = _transactionConnectionWait,
  }) : _timeout = timeout,
       _maxConnections = maxConnections,
       _connectionWait = connectionWait;

  /// A connection over [pool] that gives up on a query after [timeout], for
  /// tests that drive a timeout without a database.
  static PostgresConnection withPoolForTest(
    Pool<void> pool, {
    Duration timeout = _statementTimeout,
    Duration connectionWait = _transactionConnectionWait,
  }) => PostgresConnection._(
    pool,
    timeout: timeout,
    connectionWait: connectionWait,
  );

  final Pool<void> _pool;
  final Duration _timeout;

  /// How long a transaction waits for a pool connection before giving up
  /// ([_transactionConnectionWait]).
  final Duration _connectionWait;

  /// The pool's size ([PostgresConfig.poolSize]), which a timeout is
  /// reported against.
  final int _maxConnections;

  // Connections this process holds, and calls still waiting for one. Only
  // read to say where a timed-out query spent its time.
  int _inUse = 0;
  int _queued = 0;

  /// Opens a connection pool from [config]. Returns a typed error on failure
  /// rather than throwing, so startup can fail cleanly.
  static Future<Result<PostgresConnection>> open(PostgresConfig config) async {
    try {
      final pool = Pool<void>.withEndpoints(
        [
          Endpoint(
            host: config.host,
            port: config.port,
            database: config.database,
            username: config.username,
            password: config.password,
          ),
        ],
        settings: PoolSettings(
          sslMode: config.verifyServer
              ? SslMode.verifyFull
              : (config.requireSsl ? SslMode.require : SslMode.disable),
          securityContext: config.verifyServer
              ? supabaseSecurityContext()
              : null,
          maxConnectionCount: config.poolSize,
          // Names this server's sessions, so a write made anywhere else
          // (the SQL Editor) moves the cache epoch (0194).
          applicationName: serverApplicationName,
        ),
      );
      // Eagerly verify connectivity so startup fails fast on misconfig.
      //
      // `postgres` opens the TCP connection lazily on first `execute`, not in
      // `Pool.withEndpoints`. If the network path to the pooler is a
      // blackhole (packets silently dropped rather than rejected) this probe
      // has no built-in bound and never returns -- and because
      // `CompositionRoot.instance()` caches a single shared bootstrap
      // `Future`, every request that reads it (auth included) would then
      // hang forever with no log and no error. We therefore bound the probe
      // with an explicit timeout and a few short retries to absorb a slow
      // pooler cold-start, so startup either succeeds quickly or fails
      // LOUDLY.
      const probeTimeout = Duration(seconds: 10);
      const maxAttempts = 3;
      Object? lastError;
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        try {
          await pool.execute('SELECT 1').timeout(probeTimeout);
          stderr.writeln(
            '[PostgresConnection] pool of ${config.poolSize} connections',
          );
          return Result.ok(
            PostgresConnection._(pool, maxConnections: config.poolSize),
          );
        } on Object catch (e) {
          lastError = e;
          if (attempt < maxAttempts) {
            await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
          }
        }
      }
      // Every attempt timed out or failed: close the pool and fail loudly so
      // the platform restarts the container instead of serving a dead
      // process that will hang on every request.
      await pool.close().catchError((_) {});
      return Result.err(
        AppError.transient(
          'db.open_failed',
          'Failed to open Postgres connection pool after $maxAttempts '
              'attempts (timeout ${probeTimeout.inSeconds}s each)',
          lastError,
        ),
      );
    } on Object catch (e) {
      return Result.err(
        AppError.transient(
          'db.open_failed',
          'Failed to open Postgres connection pool',
          e,
        ),
      );
    }
  }

  /// Runs a liveness probe. `Ok(true)` when the DB answers `SELECT 1`.
  Future<Result<bool>> ping() async {
    try {
      final result = await _pool.execute('SELECT 1').timeout(_statementTimeout);
      return Result.ok(result.isNotEmpty);
    } on Object catch (e) {
      return Result.err(
        AppError.transient('db.ping_failed', 'Database ping failed', e),
      );
    }
  }

  /// Runs a parameterized query and returns each row as a column-name map.
  ///
  /// Named parameters (`@name`) are always used, so values are bound by the
  /// driver's extended-query protocol and can never be string-concatenated into
  /// SQL — the sole safe path for untrusted input (Security ADR, Section 2).
  /// Any driver failure is surfaced as an [ErrorKind.transient] error rather
  /// than thrown, keeping the adapter total.
  ///
  /// API verified against `postgres` 3.5.x (2026-07-09):
  ///   * `Session.execute(Sql.named(String), {Map<String, Object?>? parameters})`
  ///   * `ResultRow.toColumnMap()` -> `Map<String, dynamic>`.
  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    // NK_TMO02_q1
    final DbRequestTally? tally = DbRequestTally.current;
    final Stopwatch clock = Stopwatch()..start();
    Duration? connectedAfter;
    _queued++;
    final work = _pool.withConnection((connection) async {
      _queued--;
      connectedAfter = clock.elapsed;
      _inUse++;
      try {
        return await connection.execute(Sql.named(sql), parameters: parameters);
      } finally {
        _inUse--;
      }
    });
    // A call that fails before it gets a connection leaves the queue too.
    unawaited(
      work.then<void>(
        (_) {},
        onError: (Object _) {
          if (connectedAfter == null) _queued--;
        },
      ),
    );
    try {
      final result = await work.timeout(_timeout);
      final rows = result
          .map((row) => row.toColumnMap())
          .toList(growable: false);
      // NK_EGR02B_4
      _noteRead(tally, sql, rows);
      return Result.ok(rows);
    } on TimeoutException catch (e) {
      final String where = _whereTheTimeWent(connectedAfter, clock.elapsed);
      stderr.writeln(
        '[PostgresConnection.query] timed out after '
        '${_timeout.inSeconds}s: $where',
      );
      return Result.err(
        AppError.transient(
          'db.query_timeout',
          'Database query timed out ($where)',
          e,
        ),
      );
    } on Object catch (e) {
      stderr.writeln('[PostgresConnection.query] $e');
      return Result.err(
        AppError.transient('db.query_failed', 'Database query failed', e),
      );
    } finally {
      // NK_TMO02_q2
      final Duration total = clock.elapsed;
      final Duration waited = connectedAfter ?? total;
      tally?.noteStatement(total - waited, wait: waited);
    }
  }

  /// Where a timed-out query spent its time: waiting for one of the pool's
  /// connections, or running on one, and how busy the pool was then.
  ///
  /// The night of 2026-10-06 logged an hour of timeouts on five routes
  /// while `pg_stat_statements` held no query slower than about two
  /// seconds since July: the time went somewhere other than running SQL.
  /// The next incident says where.
  String _whereTheTimeWent(Duration? connectedAfter, Duration total) {
    String seconds(Duration d) =>
        '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';
    final String spent = connectedAfter == null
        ? 'still waiting for a connection after ${seconds(total)}'
        : 'waited ${seconds(connectedAfter)} for a connection, '
              'ran ${seconds(total - connectedAfter)}';
    return '$spent; connections in use $_inUse/$_maxConnections, '
        'waiting $_queued';
  }

  /// Runs [action] inside a single database transaction, committing when it
  /// returns [Ok] and rolling the whole transaction back when it returns [Err].
  ///
  /// Every statement [action] issues against the [DbExecutor] it is handed runs
  /// in the *same* transaction, so a multi-statement write (e.g. a prediction's
  /// parent row plus its child score rows) is all-or-nothing: a failure on any
  /// statement leaves no partial row behind — critical where a half-written
  /// forecast would corrupt the protected competitive record (Axiom 5).
  ///
  /// Implementation: `postgres` 3.5.x [Pool.runTx] commits when its callback
  /// completes normally and rolls back if it throws. Because [action] reports
  /// failure as an [Err] (never an exception — the adapter is total), a private
  /// sentinel is thrown to force the rollback and is then unwrapped back into
  /// the original [Err], so no exception escapes this method. A genuinely
  /// unexpected driver throw is caught and surfaced as [ErrorKind.transient].
  ///
  /// API verified against `postgres` 3.5.x (2026-07-11):
  ///   * `Pool.runTx<R>(Future<R> Function(TxSession), {TransactionSettings?})`
  ///   * `TxSession` implements `Session` → `execute(Sql.named(...), ...)`.
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) async {
    // Counted like a query: a transaction holds its connection throughout.
    var started = false;
    // NK_TMO02_t1
    final DbRequestTally? tally = DbRequestTally.current;
    final Stopwatch txClock = Stopwatch()..start();
    Duration? startedAfter;
    var abandoned = false;
    final Completer<void> gaveUp = Completer<void>();
    // Waiting for a connection is bounded; running is not (each statement
    // already is, in [_TxExecutor]), so no write is cut in the middle. Past
    // the wait the caller gets an error while its client still listens, and
    // a connection that reaches the transaction later ends it at once,
    // without running [action].
    final Timer deadline = Timer(_connectionWait, () {
      if (!started && !gaveUp.isCompleted) {
        abandoned = true;
        gaveUp.complete();
      }
    });
    _queued++;
    try {
      final Future<T> work = _pool.runTx<T>((session) async {
        if (abandoned) throw const _AbandonedSignal();
        started = true;
        // NK_TMO02_t2
        startedAfter = txClock.elapsed;
        _queued--;
        _inUse++;
        try {
          final result = await action(_TxExecutor(session, tally));
          return switch (result) {
            Ok<T>(:final value) => value,
            // Force a rollback by throwing; carry the Err out to rethrow-unwrap.
            Err<T>(:final error) => throw _RollbackSignal(error),
          };
        } finally {
          _inUse--;
        }
      });
      // An abandoned transaction ends later with a signal nobody awaits.
      unawaited(work.then<void>((_) {}, onError: (Object _, StackTrace _) {}));
      final Object? outcome = await Future.any<Object?>(<Future<Object?>>[
        work,
        gaveUp.future.then<Object?>((_) => const _GaveUp()),
      ]);
      if (outcome is _GaveUp) {
        final String seconds = (_connectionWait.inMilliseconds / 1000)
            .toStringAsFixed(1);
        final String where =
            'waited ${seconds}s for a connection and gave up; connections '
            'in use $_inUse/$_maxConnections, waiting $_queued';
        stderr.writeln('[PostgresConnection.runInTransaction] $where');
        return Result.err(
          AppError.transient(
            'db.tx_connection_timeout',
            'Database transaction timed out ($where)',
          ),
        );
      }
      return Result.ok(outcome as T);
    } on _RollbackSignal catch (signal) {
      // The transaction rolled back cleanly; return the domain error verbatim.
      return Result.err(signal.error);
    } on Object catch (e) {
      stderr.writeln('[PostgresConnection.runInTransaction] $e');
      return Result.err(
        AppError.transient('db.tx_failed', 'Database transaction failed', e),
      );
    } finally {
      deadline.cancel();
      if (!started) _queued--;
      // NK_TMO02_t3
      final Duration spent = txClock.elapsed;
      final Duration? beganAfter = startedAfter;
      tally?.noteTransaction(
        wait: beganAfter ?? spent,
        held: beganAfter == null ? Duration.zero : spent - beganAfter,
      );
    }
  }

  /// Closes the pool. Called on graceful shutdown.
  Future<void> close() => _pool.close();
}

// NK_EGR02B_6
/// Adds what one statement returned to the request's tally and to the
/// process's egress tally ([DbRequestTally.egress], egr02b). It does nothing
/// while the process is not measuring, and it never fails the statement: a
/// value the estimate cannot size costs the measure, not the read.
void _noteRead(
  DbRequestTally? tally,
  String sql,
  List<Map<String, dynamic>> rows,
) {
  final DbEgressTally? egress = DbRequestTally.egress;
  if (egress == null) return;
  try {
    final int bytes = estimateDbRowsBytes(rows);
    egress.note(
      key: tally?.route ?? DbRequestTally.noRoute,
      statement: _egressStatement(sql),
      rows: rows.length,
      bytes: bytes,
    );
    tally?.noteRead(rows: rows.length, bytes: bytes);
  } on Object {
    // Measuring is best effort; the read itself has already succeeded.
  }
}

/// The most of a statement's text an egress key carries (d3).
const int _egressStatementLength = 70;

/// How many statements keep their key, so a statement built with its values
/// in the text cannot grow the map without end.
const int _egressStatementsKept = 512;

final RegExp _whitespace = RegExp(r'\s+');
final RegExp _notPrintable = RegExp(r'[^\x20-\x7E]');
final Map<String, String> _egressStatements = <String, String>{};

/// [sql] as the egress tally keys it (d3), made once per distinct text.
String _egressStatement(String sql) {
  final String? known = _egressStatements[sql];
  if (known != null) return known;
  if (_egressStatements.length >= _egressStatementsKept) {
    _egressStatements.clear();
  }
  return _egressStatements[sql] = _egressKey(sql);
}

/// The text with its ids and numbers hidden the way the error log hides
/// them, its first 70 characters in printable ASCII, and a hash of the whole
/// text, so that two statements that begin alike stay two keys. A statement
/// holds only `@named` placeholders (Security ADR, Section 2): no parameter
/// value is part of it.
String _egressKey(String sql) {
  final String flat = ErrorFingerprint.normalizeVariable(
    sql.replaceAll(_whitespace, ' ').trim(),
  );
  var hash = 0x811c9dc5;
  for (final int unit in flat.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  final String head = flat.length > _egressStatementLength
      ? flat.substring(0, _egressStatementLength)
      : flat;
  final String id = hash.toRadixString(16).padLeft(8, '0');
  return '${head.replaceAll(_notPrintable, '?')} #$id';
}

/// Thrown inside [PostgresConnection.runInTransaction] to force `Pool.runTx` to
/// roll back when the caller's action returned an [Err]; caught and unwrapped
/// so no exception ever escapes the total adapter surface.
final class _RollbackSignal implements Exception {
  const _RollbackSignal(this.error);

  final AppError error;
}

/// What [PostgresConnection.runInTransaction] hears when its wait for a
/// connection ran out first.
final class _GaveUp {
  const _GaveUp();
}

/// Thrown inside a transaction whose caller already gave up waiting, so a
/// connection that arrives late rolls it back without running any work.
final class _AbandonedSignal implements Exception {
  const _AbandonedSignal();
}

/// A [DbExecutor] backed by a `postgres` [TxSession], so a repository's write
/// helpers issue their statements inside the enclosing transaction. Mirrors
/// [PostgresConnection.query]'s contract (named parameters, total `Result`
/// return, column-name-map rows), differing only in that the statement runs in
/// the transaction rather than autocommit.
final class _TxExecutor implements DbExecutor {
  const _TxExecutor(this._session, this._tally);

  final Session _session;

  /// The request's tally (tmo02), taken when the transaction was asked for,
  /// so a statement is noted wherever the driver runs this code. Null
  /// outside a request.
  final DbRequestTally? _tally;

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    // NK_TMO02_x1
    final Stopwatch clock = Stopwatch()..start();
    try {
      final result = await _session
          .execute(Sql.named(sql), parameters: parameters)
          .timeout(_statementTimeout);
      final rows = result
          .map((row) => row.toColumnMap())
          .toList(growable: false);
      // NK_EGR02B_5
      _noteRead(_tally, sql, rows);
      return Result.ok(rows);
    } on TimeoutException catch (e) {
      // A stalled statement inside a transaction holds a pool connection AND
      // an open transaction; runInTransaction turns this Err into a rollback.
      stderr.writeln(
        '[_TxExecutor.query] timed out after '
        '${_statementTimeout.inSeconds}s',
      );
      return Result.err(
        AppError.transient('db.query_timeout', 'Database query timed out', e),
      );
    } on Object catch (e) {
      // Surface as transient; runInTransaction converts a returned Err into a
      // rollback. Re-raising the underlying driver exception is avoided so the
      // integrity-violation `cause` (ServerException) still reaches the adapter
      // reclassifier via the returned Err — see PostgresPredictionRepository.
      stderr.writeln('[_TxExecutor.query] $e');
      return Result.err(
        AppError.transient('db.query_failed', 'Database query failed', e),
      );
    } finally {
      // NK_TMO02_x2
      _tally?.noteStatement(clock.elapsed);
    }
  }
}
