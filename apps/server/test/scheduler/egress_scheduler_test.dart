// NK_EGR02C_8
import 'dart:async';

import 'package:infrastructure/infrastructure.dart'
    show DbEgressTally, DbRequestTally;
import 'package:server/scheduler/egress_scheduler.dart';
import 'package:server/scheduler/phased_timer.dart';
import 'package:test/test.dart';

/// A timer that only records whether it was cancelled.
final class _FakeTimer implements Timer {
  bool cancelled = false;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;

  @override
  void cancel() => cancelled = true;
}

void main() {
  late List<String> lines;
  late List<Duration> onceDurations;
  late List<void Function()> onceCallbacks;
  late List<Duration> periods;
  late List<void Function(Timer)> periodCallbacks;
  late List<_FakeTimer> made;
  late Duration elapsed;

  Timer once(Duration d, void Function() cb) {
    onceDurations.add(d);
    onceCallbacks.add(cb);
    final _FakeTimer t = _FakeTimer();
    made.add(t);
    return t;
  }

  Timer every(Duration d, void Function(Timer) cb) {
    periods.add(d);
    periodCallbacks.add(cb);
    final _FakeTimer t = _FakeTimer();
    made.add(t);
    return t;
  }

  Timer? start(Map<String, String> environment) => startEgressScheduler(
    environment,
    log: lines.add,
    clock: () => elapsed,
    once: once,
    every: every,
  );

  /// Lets the phase pass and runs one period, as the real timers would.
  void fireOnePeriod() {
    onceCallbacks.last();
    periodCallbacks.last(made.last);
  }

  setUp(() {
    lines = <String>[];
    onceDurations = <Duration>[];
    onceCallbacks = <void Function()>[];
    periods = <Duration>[];
    periodCallbacks = <void Function(Timer)>[];
    made = <_FakeTimer>[];
    elapsed = Duration.zero;
    DbRequestTally.egress = null;
  });

  tearDown(() => DbRequestTally.egress = null);

  group('switch', () {
    test('is on for exactly 1', () {
      expect(egressLogEnabled(<String, String>{egressLogEnvKey: '1'}), isTrue);
      expect(
        egressLogEnabled(<String, String>{egressLogEnvKey: ' 1 '}),
        isTrue,
      );
    });

    test('is off when unset, empty or anything but 1', () {
      expect(egressLogEnabled(const <String, String>{}), isFalse);
      for (final String value in <String>[
        '',
        '0',
        'on',
        'true',
        'yes',
        '11',
        'off',
      ]) {
        expect(
          egressLogEnabled(<String, String>{egressLogEnvKey: value}),
          isFalse,
          reason: 'value "$value"',
        );
      }
    });

    test('off: no timer, no tally, no line', () {
      final Timer? timer = start(const <String, String>{});

      expect(timer, isNull);
      expect(DbRequestTally.egress, isNull);
      expect(lines, isEmpty);
      expect(made, isEmpty);
    });

    test('0 is off too', () {
      final Timer? timer = start(<String, String>{egressLogEnvKey: '0'});

      expect(timer, isNull);
      expect(DbRequestTally.egress, isNull);
      expect(made, isEmpty);
    });
  });

  group('on', () {
    test('starts the tally and says so, and reports every 30 minutes', () {
      final Timer? timer = start(<String, String>{egressLogEnvKey: '1'});

      expect(timer, isNotNull);
      expect(DbRequestTally.egress, isA<DbEgressTally>());
      expect(lines, hasLength(1));
      expect(lines.single, startsWith('[db-egress] started'));
      expect(onceDurations, <Duration>[egressLogPhase]);
      expect(periods, isEmpty, reason: 'no period before the phase');

      onceCallbacks.single();
      expect(periods, <Duration>[const Duration(minutes: 30)]);
      expect(lines, hasLength(1), reason: 'the first report is a tick later');
    });

    test('names the largest keys first, 12 at most, with the statement', () {
      start(<String, String>{egressLogEnvKey: '1'});
      lines.clear();
      final DbEgressTally tally = DbRequestTally.egress!;
      for (var i = 0; i < 14; i++) {
        tally.note(
          key: 'GET /k$i',
          statement: 'select k$i #${i.toRadixString(16).padLeft(8, '0')}',
          rows: 10,
          bytes: (i + 1) * 1024,
        );
      }
      elapsed = const Duration(minutes: 30);

      fireOnePeriod();

      expect(lines, hasLength(13));
      expect(
        lines.first,
        '[db-egress] window_s=1800 calls=14 rows=140 kb=105.0 keys=14 '
        'shown=12 shown_kb=102.0',
      );
      expect(
        lines[1],
        '[db-egress] #1 kb=14.0 rows=10 calls=1 '
        '| GET /k13 | select k13 #0000000d',
      );
      expect(
        lines.last,
        '[db-egress] #12 kb=3.0 rows=10 calls=1 '
        '| GET /k2 | select k2 #00000002',
      );
    });

    test('the next report starts from nothing', () {
      start(<String, String>{egressLogEnvKey: '1'});
      lines.clear();
      DbRequestTally.egress!.note(
        key: 'job h2h-league',
        statement: 'select 1 #00000001',
        rows: 3,
        bytes: 2048,
      );
      elapsed = const Duration(minutes: 30);
      fireOnePeriod();
      lines.clear();

      elapsed = const Duration(minutes: 60);
      periodCallbacks.last(made.last);

      expect(lines, <String>[
        '[db-egress] window_s=1800 calls=0 rows=0 kb=0.0 keys=0 '
            'shown=0 shown_kb=0.0',
      ]);
    });

    test('the first window is as long as the process has run', () {
      start(<String, String>{egressLogEnvKey: '1'});
      lines.clear();
      elapsed = const Duration(minutes: 30, seconds: 18);

      fireOnePeriod();

      expect(lines.single, startsWith('[db-egress] window_s=1818 '));
    });
  });

  group('egressReportLines', () {
    test('an empty report is one summary line', () {
      final DbEgressTally tally = DbEgressTally();

      expect(
        egressReportLines(tally.drain(), window: const Duration(seconds: 5)),
        <String>[
          '[db-egress] window_s=5 calls=0 rows=0 kb=0.0 keys=0 '
              'shown=0 shown_kb=0.0',
        ],
      );
    });

    test('keys beyond the cap are summed, not named', () {
      final DbEgressTally tally = DbEgressTally(maxEntries: 1);
      tally.note(key: 'a', statement: 's', rows: 1, bytes: 1024);
      tally.note(key: 'b', statement: 's', rows: 2, bytes: 3072);

      final List<String> out = egressReportLines(
        tally.drain(),
        window: const Duration(minutes: 1),
      );

      expect(out.first, contains('calls=2 rows=3 kb=4.0 keys=2'));
      expect(out[1], contains('| (other) | (other)'));
    });
  });
}
