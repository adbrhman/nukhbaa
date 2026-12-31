// NK_EGR02C_7
import 'dart:async';

import 'package:infrastructure/infrastructure.dart'
    show DbEgressEntry, DbEgressReport, DbEgressTally, DbRequestTally;
import 'package:server/http/response_size_tally.dart'; // NKimp01c_5
import 'package:server/scheduler/phased_timer.dart';

/// Environment variable that turns the egress report on (egr02c).
const String egressLogEnvKey = 'NUKHBA_DB_EGRESS_LOG';

/// How often the report is printed.
const Duration egressLogTick = Duration(minutes: 30);

/// How many keys one report names.
const int egressLogTop = 12;

/// Whether [egressLogEnvKey] is on in [environment]: exactly `1`.
///
/// Unset, empty or anything else is off, so a server that never sets it
/// sizes nothing and prints nothing.
bool egressLogEnabled(Map<String, String> environment) =>
    (environment[egressLogEnvKey] ?? '').trim() == '1';

/// The lines one report prints: a summary of everything read since the last
/// report, then the [top] largest keys.
///
/// Each key is a request or a job, then the start of the statement with its
/// numbers and ids hidden (owner decision d3, 2026-12-13), then the first
/// eight characters of the hash of the whole statement:
///
/// `[db-egress] #1 kb=812.4 rows=4410 calls=33 | GET /x | select ... #1a2b3c4d`
///
/// `kb` is an estimate of the values read (`estimateDbRowsBytes`), not the
/// bytes of the protocol. [window] is the time the report covers.
List<String> egressReportLines(
  DbEgressReport report, {
  required Duration window,
  int top = egressLogTop,
}) {
  final List<DbEgressEntry> shown = report.entries.take(top).toList();
  final int shownBytes = shown.fold<int>(
    0,
    (int sum, DbEgressEntry entry) => sum + entry.bytes,
  );
  return <String>[
    '[db-egress] window_s=${window.inSeconds} calls=${report.calls} '
        'rows=${report.rows} kb=${_kb(report.bytes)} '
        'keys=${report.entries.length} shown=${shown.length} '
        'shown_kb=${_kb(shownBytes)}',
    for (var i = 0; i < shown.length; i++)
      '[db-egress] #${i + 1} kb=${_kb(shown[i].bytes)} '
          'rows=${shown[i].rows} calls=${shown[i].calls} '
          '| ${shown[i].key} | ${shown[i].statement}',
  ];
}

// NKimp01c_6
/// The lines for what the server answered since the last report (imp01c): a
/// summary, then the [top] routes that sent the most, in the order of
/// [entries]. No response, no line.
///
/// `[db-egress] resp #1 kb=812.4 calls=33 unsized=0 max_kb=40.2 | GET /x`
///
/// `kb` is the sum of the sizes the responses declared, before any
/// compression, and `max_kb` the largest one. `unsized` responses declared
/// none and add nothing to either.
List<String> responseSizeLines(
  List<ResponseSizeEntry> entries, {
  required Duration window,
  int top = egressLogTop,
}) {
  if (entries.isEmpty) {
    return const <String>[];
  }
  var calls = 0;
  var unsized = 0;
  var bytes = 0;
  for (final ResponseSizeEntry entry in entries) {
    calls += entry.calls;
    unsized += entry.unsized;
    bytes += entry.bytes;
  }
  final List<ResponseSizeEntry> shown = entries.take(top).toList();
  final int shownBytes = shown.fold<int>(
    0,
    (int sum, ResponseSizeEntry entry) => sum + entry.bytes,
  );
  return <String>[
    '[db-egress] resp window_s=${window.inSeconds} calls=$calls '
        'unsized=$unsized kb=${_kb(bytes)} routes=${entries.length} '
        'shown=${shown.length} shown_kb=${_kb(shownBytes)}',
    for (var i = 0; i < shown.length; i++)
      '[db-egress] resp #${i + 1} kb=${_kb(shown[i].bytes)} '
          'calls=${shown[i].calls} unsized=${shown[i].unsized} '
          'max_kb=${_kb(shown[i].largest)} | ${shown[i].key}',
  ];
}

String _kb(int bytes) => (bytes / 1024).toStringAsFixed(1);

/// Starts the egress report, or returns null when [egressLogEnvKey] is not `1`
/// in [environment] (egr02c).
///
/// On, it makes the process add up what every statement reads
/// ([DbRequestTally.egress]) and, every [egressLogTick], prints the report
/// and starts the next one from nothing. Off, nothing is sized and nothing
/// is printed.
///
/// [log], [clock], [once] and [every] are for tests: the line sink (default
/// `print`), a monotonic clock and the timer factories.
Timer? startEgressScheduler(
  Map<String, String> environment, {
  void Function(String line)? log,
  Duration Function()? clock,
  OneShotTimerFactory once = Timer.new,
  PeriodicTimerFactory every = Timer.periodic,
}) {
  if (!egressLogEnabled(environment)) {
    return null;
  }
  final DbEgressTally tally = DbEgressTally();
  DbRequestTally.egress = tally;
  // NKimp01c_7
  final ResponseSizeTally sizes = ResponseSizeTally();
  ResponseSizeTally.active = sizes;
  final void Function(String line) write = log ?? _printLine;
  final Stopwatch watch = Stopwatch()..start();
  final Duration Function() now = clock ?? (() => watch.elapsed);
  var since = now();
  write(
    '[db-egress] started: the $egressLogTop largest keys every '
    '${egressLogTick.inMinutes} minutes',
  );
  return phasedPeriodic(
    egressLogPhase,
    egressLogTick,
    (_) {
      try {
        final Duration at = now();
        final Duration window = at - since;
        since = at;
        for (final String line in egressReportLines(
          tally.drain(),
          window: window,
        )) {
          write(line);
        }
        // NKimp01c_8
        for (final String line in responseSizeLines(
          sizes.drain(),
          window: window,
        )) {
          write(line);
        }
      } on Object catch (error) {
        write('[db-egress] report failed: $error');
      }
    },
    once: once,
    every: every,
  );
}

void _printLine(String line) {
  // ignore: avoid_print
  print(line);
}
