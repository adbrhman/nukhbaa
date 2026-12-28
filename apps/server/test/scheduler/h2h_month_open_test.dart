import 'dart:async';

import 'package:server/scheduler/h2h_league_scheduler.dart';
import 'package:test/test.dart';

final class _NoTimer implements Timer {
  @override
  void cancel() {}

  @override
  bool get isActive => true;

  @override
  int get tick => 0;
}

void main() {
  // 1 January 2027, 00:00 Riyadh.
  final opens = DateTime.utc(2026, 12, 31, 21);

  test('the month opening runs come before 00:02 Riyadh, then re-arm', () {
    var now = DateTime.utc(2026, 12, 29, 9);
    final waits = <Duration>[];
    final callbacks = <void Function()>[];
    var runs = 0;
    scheduleH2hMonthOpen(
      () => runs++,
      clock: () => now,
      once: (wait, callback) {
        waits.add(wait);
        callbacks.add(callback);
        return _NoTimer();
      },
    );

    expect(
      [for (final wait in waits) now.add(wait)],
      [for (final offset in h2hMonthOpenRuns) opens.add(offset)],
    );
    expect(
      h2hMonthOpenRuns.every((o) => o < const Duration(minutes: 2)),
      isTrue,
    );

    now = opens.add(h2hMonthOpenRuns.first);
    callbacks.first();

    expect(runs, 1);
    expect(
      now.add(waits.last),
      DateTime.utc(2027, 1, 31, 21).add(h2hMonthOpenRuns.first),
    );
  });
}
