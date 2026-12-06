import 'dart:async';

/// Environment variable holding the loop-lag threshold, in milliseconds.
const String loopLagEnvKey = 'NUKHBA_LOOP_LAG_MS';

/// The threshold used when [loopLagEnvKey] is unset or not a number.
const Duration defaultLoopLagThreshold = Duration(milliseconds: 1000);

/// How often the probe's timer is due.
const Duration loopLagPeriod = Duration(milliseconds: 500);

/// How late the event loop must be before it is logged, from [environment].
///
/// Unset, empty, not a whole number or negative: [defaultLoopLagThreshold].
/// `0`: null, meaning the probe is off.
Duration? loopLagThreshold(Map<String, String> environment) {
  final String raw = (environment[loopLagEnvKey] ?? '').trim();
  final int? millis = int.tryParse(raw);
  if (millis == null || millis < 0) {
    return defaultLoopLagThreshold;
  }
  return millis == 0 ? null : Duration(milliseconds: millis);
}

/// A running probe; [stop] ends it.
final class LoopLagProbe {
  LoopLagProbe._(this._cancel);

  final void Function() _cancel;

  /// Stops the probe: no further timer is set.
  void stop() => _cancel();
}

/// Starts the event-loop lag probe (perf02), or returns null when
/// [loopLagEnvKey] is `0`.
///
/// This process serves every request and runs every scheduler on one event
/// loop. A timer due in [loopLagPeriod] fires late when something kept the
/// loop busy, and by exactly that much, so each time it fires the probe
/// measures how late it was and, at [loopLagThreshold] or more, prints one
/// line:
///
/// `[loop-lag] lag_ms=1450 threshold_ms=1000`
///
/// A one-shot timer set again at every tick is used rather than a periodic
/// one, so that a long stall is reported once and not once per missed tick.
/// The line says how long the loop was blocked, not by what.
///
/// [clock], [log] and [after] are for tests: a monotonic clock, the line
/// sink (default `print`) and the timer factory.
LoopLagProbe? startLoopLagProbe(
  Map<String, String> environment, {
  Duration Function()? clock,
  void Function(String line)? log,
  Timer Function(Duration delay, void Function() callback)? after,
}) {
  final Duration? threshold = loopLagThreshold(environment);
  if (threshold == null) {
    return null;
  }
  final Stopwatch watch = Stopwatch()..start();
  final Duration Function() now = clock ?? (() => watch.elapsed);
  final void Function(String line) write = log ?? _printLine;
  final Timer Function(Duration, void Function()) schedule = after ?? Timer.new;
  var stopped = false;
  Timer? timer;
  var last = now();

  void tick() {
    if (stopped) {
      return;
    }
    final Duration at = now();
    final Duration lag = at - last - loopLagPeriod;
    last = at;
    if (lag >= threshold) {
      write(
        '[loop-lag] lag_ms=${lag.inMilliseconds} '
        'threshold_ms=${threshold.inMilliseconds}',
      );
    }
    timer = schedule(loopLagPeriod, tick);
  }

  timer = schedule(loopLagPeriod, tick);
  return LoopLagProbe._(() {
    stopped = true;
    timer?.cancel();
  });
}

void _printLine(String line) {
  // ignore: avoid_print
  print(line);
}
