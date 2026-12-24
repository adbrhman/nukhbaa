import 'dart:async';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _done = H2hRoundId('aaaaaaaa-0000-0000-0000-000000000001');
const _live = H2hRoundId('aaaaaaaa-0000-0000-0000-000000000002');
const _ahead = H2hRoundId('aaaaaaaa-0000-0000-0000-000000000003');
const _player = UserId('bbbbbbbb-0000-0000-0000-000000000001');

H2hRound _round(H2hRoundId id, int number, {bool locked = true}) => H2hRound(
  id: id,
  monthStart: DateTime.utc(2026, 12),
  number: number,
  day: DateTime.utc(2026, 12, number),
  fixtureCount: 3,
  approvedBy: null,
  lockedAt: locked ? DateTime.utc(2026, 12, number, 9) : null,
);

H2hRoundAttendance _row(H2hRoundId id, DateTime lastKickoff) =>
    H2hRoundAttendance(
      roundId: id,
      fixtures: 3,
      lastKickoff: lastKickoff,
      present: {_player},
    );

final class _Moves implements H2hSeatMoveStore {
  final List<List<H2hRoundId>> asked = [];
  final Map<H2hRoundId, H2hRoundAttendance> rows = {};
  Result<List<H2hRoundAttendance>>? failure;
  Completer<void>? gate;
  int movesReads = 0;

  @override
  Future<Result<List<H2hRoundAttendance>>> attendance(
    List<H2hRound> rounds,
  ) async {
    asked.add([for (final r in rounds) r.id]);
    final pending = gate;
    if (pending != null) {
      await pending.future;
    }
    return failure ?? Result.ok([for (final r in rounds) ?rows[r.id]]);
  }

  @override
  Future<Result<List<H2hSeatMove>>> movesOf(DateTime monthStart) async {
    movesReads++;
    return const Result.ok(<H2hSeatMove>[]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<H2hRoundId> _ids(Result<List<H2hRoundAttendance>> result) => [
  for (final a in (result as Ok<List<H2hRoundAttendance>>).value) a.roundId,
];

void main() {
  late DateTime clock;
  late _Moves inner;
  late CachedH2hAttendanceStore store;
  final rounds = [
    _round(_done, 23),
    _round(_live, 24),
    _round(_ahead, 25, locked: false),
  ];

  setUp(() {
    clock = DateTime.utc(2026, 12, 24, 18);
    inner = _Moves()
      ..rows[_done] = _row(_done, DateTime.utc(2026, 12, 23, 20))
      ..rows[_live] = _row(_live, DateTime.utc(2026, 12, 24, 17, 45));
    store = CachedH2hAttendanceStore(inner, now: () => clock);
  });

  test('a finished round is read once, the others each time', () async {
    final first = await store.attendance(rounds);
    final again = await store.attendance(rounds);
    expect(_ids(first), [_done, _live]);
    expect(_ids(again), [_done, _live]);
    expect(inner.asked, [
      [_done, _live, _ahead],
      [_live, _ahead],
    ]);
  });

  test('a round is held from 30 minutes after its last kickoff', () async {
    await store.attendance(rounds);
    clock = DateTime.utc(2026, 12, 24, 18, 15);
    await store.attendance(rounds);
    await store.attendance(rounds);
    expect(inner.asked.last, [_ahead]);
  });

  test('a held round is read again after 6 hours and after forget', () async {
    await store.attendance([rounds.first]);
    clock = clock.add(const Duration(hours: 5, minutes: 59));
    await store.attendance([rounds.first]);
    expect(inner.asked, hasLength(1));
    clock = clock.add(const Duration(minutes: 1));
    await store.attendance([rounds.first]);
    expect(inner.asked, hasLength(2));
    store.forget();
    await store.attendance([rounds.first]);
    expect(inner.asked, hasLength(3));
  });

  test('a read in flight during forget is not held', () async {
    inner.gate = Completer<void>();
    final pending = store.attendance([rounds.first]);
    store.forget();
    inner.gate!.complete();
    await pending;
    await store.attendance([rounds.first]);
    expect(inner.asked, hasLength(2));
  });

  test('an error is returned and nothing is held', () async {
    inner.failure = const Result.err(AppError.transient('x.y', 'down'));
    final failed = await store.attendance([rounds.first]);
    expect(failed, isA<Err<List<H2hRoundAttendance>>>());
    inner.failure = null;
    final read = await store.attendance([rounds.first]);
    expect(_ids(read), [_done]);
    expect(inner.asked, hasLength(2));
  });

  test('the other calls pass straight through', () async {
    await store.movesOf(DateTime.utc(2026, 12));
    await store.movesOf(DateTime.utc(2026, 12));
    expect(inner.movesReads, 2);
  });
}
