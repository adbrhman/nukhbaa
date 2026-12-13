// NK_EGR02C_7
import 'dart:async';

import 'package:infrastructure/infrastructure.dart'
    show DbEgressEntry, DbEgressReport, DbEgressTally, DbRequestTally;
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
