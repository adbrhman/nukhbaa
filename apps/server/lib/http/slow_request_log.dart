import 'package:dart_frog/dart_frog.dart';
import 'package:infrastructure/infrastructure.dart' show DbRequestTally;
import 'package:server/http/request_scope.dart';
import 'package:server/http/response_size_tally.dart'; // NKimp01c_2
import 'package:shared/shared.dart';

/// Environment variable holding the slow-request threshold, in milliseconds.
const String slowRequestEnvKey = 'NUKHBA_SLOW_REQUEST_MS';

/// The threshold used when [slowRequestEnvKey] is unset or not a number.
const Duration defaultSlowRequestThreshold = Duration(milliseconds: 2000);

/// How long a request may take before it is logged, from [environment].
///
/// Unset, empty, not a whole number or negative: [defaultSlowRequestThreshold].
/// `0`: null, meaning the log is off. The value is read at boot, so it
/// changes on the host without a release.
Duration? slowRequestThreshold(Map<String, String> environment) {
  final String raw = (environment[slowRequestEnvKey] ?? '').trim();
  final int? millis = int.tryParse(raw);
  if (millis == null || millis < 0) {
    return defaultSlowRequestThreshold;
  }
  return millis == 0 ? null : Duration(milliseconds: millis);
}

/// The longest path a log line carries.
const int slowRequestMaxPathLength = 120;

/// [path] as one log line may carry it: ids and numbers replaced the way the
/// error log replaces them (`:id`, `:n`), every character outside
/// `A-Z a-z 0-9 / _ . : -` replaced by `?` (a path is chosen by the caller,
/// so it must not be able to start a line of its own), and cut at
/// [slowRequestMaxPathLength]. The query string is never part of it.
String slowRequestPath(String path) {
  final String normalized = ErrorFingerprint.normalizeVariable(path);
  final String safe = normalized.replaceAll(RegExp(r'[^A-Za-z0-9/_.:-]'), '?');
  return safe.length > slowRequestMaxPathLength
      ? safe.substring(0, slowRequestMaxPathLength)
      : safe;
}

// The requests running now in this process. One count for the whole process,
// not one per wrapped handler, so it stays right however many times the
// framework builds the middleware.
int _running = 0;

/// Wraps a handler so that a request that takes [threshold] or longer leaves
/// one line in the container log (perf02):
///
/// `[slow-request] method=GET path=/seasons/:n/live status=200 ms=2310
/// id=<request id> inflight=3 db_stmts=12 db_time=420 db_max=95 db_wait=3
/// db_tx=1 db_tx_held=380`
///
/// The `db_` fields (tmo02) say where the request's time went, in
/// milliseconds: the statements that finished and their summed time on a
/// connection, the longest one, the summed wait for a pool connection, and
/// the transactions with the summed time they held a connection. A request
/// whose `ms` is far above all of these spent it outside the database (see
/// [DbRequestTally]).
///
/// While the egress tally is on ([DbRequestTally.egress], egr02b) the line
/// ends with `db_rows` and `db_kb`, the rows the request's statements
/// returned and their estimated size in kilobytes, and the request is the
/// key those statements are filed under: its method and its path hidden as
/// above (`GET /seasons/:n/live`). Off, the line is the one described here.
///
/// While it is on, the declared size of every response, slow or not, is added
/// to [ResponseSizeTally.active] under that same key (imp01c). A request whose
/// handler threw has no response and is not counted.
///
/// `inflight` is how many other requests of this process (every route, not
/// one) were running when this one came in.
/// `status` is `error` when the handler threw, and `id` is `-` when the
/// response carries no [requestIdHeader] (a gate answered before the id was
/// made). There is no query string, no header and no body in the line, and
/// the path has its ids hidden.
///
/// Put it outside every other layer so the time covers all of them. It
/// changes nothing about the response. A request the client gave up on still
/// runs to its end here, and is logged then; one that never ends is not.
Middleware slowRequestLog({
  required Duration threshold,
  void Function(String line)? log,
  Duration Function()? clock,
}) {
  final Stopwatch watch = Stopwatch()..start();
  final Duration Function() now = clock ?? (() => watch.elapsed);
  final void Function(String line) write = log ?? _printLine;
  return (Handler handler) => (RequestContext context) async {
    // NK_TMO02_s1
    // NK_EGR02B_7
    // NKimp01c_3
    final String? route = DbRequestTally.egress == null
        ? null
        : '${context.request.method.value} '
              '${slowRequestPath(context.request.uri.path)}';
    final DbRequestTally tally = DbRequestTally(route: route);
    final int others = _running;
    _running++;
    final Duration started = now();
    var status = 'error';
    var id = '-';
    try {
      // NK_TMO02_s2
      final Response response = await tally.run(() => handler(context));
      status = response.statusCode.toString();
      id = response.headers[requestIdHeader] ?? '-';
      // NKimp01c_4
      // The headers only: the body is never read.
      if (route != null) {
        ResponseSizeTally.active?.note(key: route, headers: response.headers);
      }
      return response;
    } finally {
      _running--;
      final Duration took = now() - started;
      if (took >= threshold) {
        final Request request = context.request;
        write(
          '[slow-request] method=${request.method.value} '
          'path=${slowRequestPath(request.uri.path)} status=$status '
          'ms=${took.inMilliseconds} id=$id inflight=$others'
          '${tally.logSuffix}',
        );
      }
    }
  };
}

void _printLine(String line) {
  // ignore: avoid_print
  print(line);
}
