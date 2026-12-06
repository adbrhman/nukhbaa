import 'dart:async';

import 'package:server/scheduler/loop_lag_probe.dart';
import 'package:test/test.dart';

/// A timer that only records whether it was cancelled.
final class _FakeTimer implements Timer {
  _FakeTimer(this.delay, this.callback);

  final Duration delay;
  final void Function() callback;
  bool cancelled = false;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;

  @override
  void cancel() => cancelled = true;
}

/// The probe with a clock and a timer factory the test drives by hand.
final class _Rig {
  _Rig([Map<String, String> env = const <String, String>{}]) {
    probe = startLoopLagProbe(
      env,
      clock: () => now,
      log: lines.add,
      after: (delay, callback) {
        final timer = _FakeTimer(delay, callback);
        timers.add(timer);
        return timer;
      },
    );
  }

  late final LoopLagProbe? probe;
  Duration now = Duration.zero;
  final List<String> lines = <String>[];
  final List<_FakeTimer> timers = <_FakeTimer>[];

  /// The loop gets to the pending timer [elapsed] after the last tick.
  void fireAfter(Duration elapsed) {
    now += elapsed;
    timers.last.callback();
  }
}

void main() {
  group('startLoopLagProbe', () {
    test('a timer on time leaves no line and sets the next one', () {
      final rig = _Rig();

      expect(rig.timers.single.delay, loopLagPeriod);
      rig.fireAfter(loopLagPeriod);
      rig.fireAfter(loopLagPeriod);

      expect(rig.lines, isEmpty);
      expect(rig.timers, hasLength(3));
      expect(rig.timers.every((t) => t.delay == loopLagPeriod), isTrue);
    });

    test('a timer fired 3 s late is reported once, with the lag', () {
      final rig = _Rig();

      rig.fireAfter(loopLagPeriod + const Duration(seconds: 3));
      rig.fireAfter(loopLagPeriod);

      expect(rig.lines, <String>['[loop-lag] lag_ms=3000 threshold_ms=1000']);
    });

    test('just under the threshold is silent, the threshold itself is not', () {
      final rig = _Rig();

      rig.fireAfter(loopLagPeriod + const Duration(milliseconds: 999));
      expect(rig.lines, isEmpty);

      rig.fireAfter(loopLagPeriod + const Duration(milliseconds: 1000));
      expect(rig.lines, <String>['[loop-lag] lag_ms=1000 threshold_ms=1000']);
    });

    test('the threshold comes from NUKHBA_LOOP_LAG_MS', () {
      final rig = _Rig(<String, String>{loopLagEnvKey: '300'});

      rig.fireAfter(loopLagPeriod + const Duration(milliseconds: 350));

      expect(rig.lines, <String>['[loop-lag] lag_ms=350 threshold_ms=300']);
    });

    test('NUKHBA_LOOP_LAG_MS=0 starts nothing', () {
      final rig = _Rig(<String, String>{loopLagEnvKey: '0'});

      expect(rig.probe, isNull);
      expect(rig.timers, isEmpty);
    });

    test('stop cancels the pending timer; a late callback does nothing', () {
      final rig = _Rig();
      final _FakeTimer pending = rig.timers.single;

      rig.probe!.stop();
      rig.fireAfter(const Duration(seconds: 10));

      expect(pending.cancelled, isTrue);
      expect(rig.lines, isEmpty);
      expect(rig.timers, hasLength(1));
    });
  });

  group('loopLagThreshold', () {
    test('unset, empty, not a number or negative: 1000 ms', () {
      for (final Map<String, String> env in <Map<String, String>>[
        <String, String>{},
        <String, String>{loopLagEnvKey: ''},
        <String, String>{loopLagEnvKey: 'abc'},
        <String, String>{loopLagEnvKey: '-1'},
      ]) {
        expect(
          loopLagThreshold(env),
          const Duration(milliseconds: 1000),
          reason: env.toString(),
        );
      }
    });

    test('a whole number is the threshold; 0 is off', () {
      expect(
        loopLagThreshold(<String, String>{loopLagEnvKey: ' 250 '}),
        const Duration(milliseconds: 250),
      );
      expect(loopLagThreshold(<String, String>{loopLagEnvKey: '0'}), isNull);
    });
  });
}
