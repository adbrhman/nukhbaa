import 'dart:async';

import 'package:application/application.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/scheduler/h2h_league_scheduler.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

/// The absence job's first read in December 2026: the month was never drawn.
final class _Leagues implements H2hLeagueStore {
  Result<H2hMonthInfo?> answer = const Result.ok(null);
  int asked = 0;

  @override
  Future<Result<H2hMonthInfo?>> monthOf(DateTime monthStart) async {
    asked++;
    return answer;
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _Unused
    implements
        H2hRoundStore,
        H2hSheetReader,
        H2hSeatMoveStore,
        PushSender,
        IdGenerator {
  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

CompositionRoot _root(_Leagues leagues) => CompositionRoot.forTesting(
  runH2hAbsence: RunH2hAbsence(
    leagues: leagues,
    rounds: _Unused(),
    sheets: _Unused(),
    moves: _Unused(),
    sender: _Unused(),
    idGenerator: _Unused(),
  ),
);

/// The other jobs of the tick are absent here and print their failure.
Future<void> _tickAt(CompositionRoot root, H2hAbsenceGate gate, DateTime now) =>
    runZoned(
      () => runH2hLeagueTick(root, now: now, absence: gate),
      zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
    );

void main() {
  final start = DateTime.utc(2026, 12, 14, 12, 3, 8);

  test('two hours of ticks read the month once in each half hour', () async {
    final leagues = _Leagues();
    final root = _root(leagues);
    final gate = H2hAbsenceGate();
    final ran = <DateTime>[];

    for (var i = 0; i < 24; i++) {
      final now = start.add(h2hLeagueTick * i);
      final before = leagues.asked;
      await _tickAt(root, gate, now);
      if (leagues.asked > before) {
        ran.add(now);
      }
    }

    expect(ran, [
      start,
      DateTime.utc(2026, 12, 14, 12, 33, 8),
      DateTime.utc(2026, 12, 14, 13, 3, 8),
      DateTime.utc(2026, 12, 14, 13, 33, 8),
    ]);
  });

  test('a failed run is tried again on the next tick', () async {
    final leagues = _Leagues()
      ..answer = const Result.err(AppError.transient('db.down', 'down'));
    final root = _root(leagues);
    final gate = H2hAbsenceGate();

    await _tickAt(root, gate, start);
    expect(leagues.asked, 1);

    leagues.answer = const Result.ok(null);
    await _tickAt(root, gate, start.add(h2hLeagueTick));
    expect(leagues.asked, 2);

    await _tickAt(root, gate, start.add(h2hLeagueTick * 2));
    expect(leagues.asked, 2);
  });
}
