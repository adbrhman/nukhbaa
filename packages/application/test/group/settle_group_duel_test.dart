import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart' show InMemoryGroupRepository, sampleCode;

// NKsqd08c2
const GroupId _groupId = GroupId('11111111-1111-1111-1111-111111111111');

UserId _user(int number) => UserId('u-${number.toString().padLeft(2, '0')}');

DateTime _utc(int month, int day, [int hour = 0]) =>
    DateTime.utc(2026, month, day, hour);

/// A Riyadh day (a UTC midnight carrying the date), as the policy writes it.
DateTime _day(int month, int day) => DateTime.utc(2026, month, day);

/// Riyadh day [day] of December is read from the first instant of the next
/// UTC day: it ends at 21:00 UTC and is read three hours later.
DateTime _dueAfter(int day) => _utc(12, day + 1);

final class _Ids implements IdGenerator {
  int _next = 0;

  @override
  String newUuid() {
    _next++;
    return '00000000-0000-4000-8000-${_next.toString().padLeft(12, '0')}';
  }
}

final class _Store implements GroupDuelStore {
  final List<GroupDuelDayWrite> writes = <GroupDuelDayWrite>[];
  final List<GroupDuelNewCycle> cycles = <GroupDuelNewCycle>[];
  AppError? stateFailure;
  AppError? writeFailure;

  @override
  Future<Result<GroupDuelState>> stateOf(GroupId groupId) async {
    final AppError? failure = stateFailure;
    if (failure != null) {
      return Result.err(failure);
    }
    if (cycles.isEmpty) {
      return const Result.ok(GroupDuelState());
    }
    final GroupDuelNewCycle cycle = cycles.last;
    return Result.ok(
      GroupDuelState(
        cycle: GroupDuelCycleState(
          id: cycle.id,
          cycleNo: cycle.cycleNo,
          startsOn: cycle.startsOn,
          roster: cycle.roster,
          settledDays: writes
              .where(
                (w) =>
                    w.cycleId == cycle.id &&
                    w.status == GroupDuelDayStatus.settled,
              )
              .length,
        ),
        lastDay: writes.isEmpty ? null : writes.last.day,
      ),
    );
  }

  @override
  Future<Result<void>> writeDay(GroupDuelDayWrite write) async {
    final AppError? failure = writeFailure;
    if (failure != null) {
      writeFailure = null;
      return Result.err(failure);
    }
    if (writes.any((w) => w.day == write.day)) {
      return const Result.err(
        AppError.invariant('group_duel.day_exists', 'The day is written.'),
      );
    }
    final GroupDuelNewCycle? opened = write.newCycle;
    if (opened != null) {
      cycles.add(opened);
    }
    writes.add(write);
    return const Result.ok(null);
  }
}

final class _Fixtures implements WeekFixtureReader {
  final Map<String, DateTime> kickoffs = <String, DateTime>{};
  AppError? failure;
  int calls = 0;

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async {
    calls++;
    final AppError? error = failure;
    if (error != null) {
      return Result.err(error);
    }
    return Result.ok(<FixtureRef>[
      for (final MapEntry<String, DateTime> entry in kickoffs.entries)
        if (!entry.value.isBefore(fromAt) && entry.value.isBefore(toAt))
          FixtureRef(entry.key),
    ]);
  }
}

final class _Settlement implements FixtureSettlementReader {
  final Set<String> settled = <String>{};
  final List<List<UserId>> playersSeen = <List<UserId>>[];
  AppError? failure;

  @override
  Future<Result<Set<FixtureRef>>> settledAmong({
    required List<FixtureRef> fixtures,
    required List<UserId> players,
  }) async {
    playersSeen.add(players);
    final AppError? error = failure;
    if (error != null) {
      return Result.err(error);
    }
    return Result.ok(<FixtureRef>{
      for (final FixtureRef fixture in fixtures)
        if (settled.contains(fixture.value)) fixture,
    });
  }
}

final class _Totals implements WeekTotalsReader {
  /// fixture id -> user id -> the points the user's prediction scored.
  final Map<String, Map<String, int>> points = <String, Map<String, int>>{};
  final List<List<String>> asked = <List<String>>[];

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async {
    asked.add(<String>[for (final FixtureRef f in fixtures) f.value]);
    final Map<String, int> sums = <String, int>{};
    for (final FixtureRef fixture in fixtures) {
      for (final MapEntry<String, int> entry
          in (points[fixture.value] ?? const <String, int>{}).entries) {
        sums[entry.key] = (sums[entry.key] ?? 0) + entry.value;
      }
    }
    return Result.ok(<WeekPlayerTotals>[
      for (final MapEntry<String, int> entry in sums.entries)
        (WeekPlayerTotals.of(
                  userId: UserId(entry.key),
                  participantId: ParticipantId('p-${entry.key}'),
                  totalPoints: entry.value,
                  fixturesScored: fixtures.length,
                  exactCount: 0,
                  decidedCount: 0,
                )
                as Ok<WeekPlayerTotals>)
            .value,
    ]);
  }
}

final class _World {
  _World({
    int members = 6,
    GroupSystem system = GroupSystem.duels,
    List<DateTime>? joinedAt,
    DateTime? duelsSince,
  }) {
    groups.seedGroup(
      Group.fromStored(
        id: _groupId,
        ownerId: _user(1),
        name: 'The Circle',
        inviteCode: (InviteCode.tryParse(sampleCode) as Ok<InviteCode>).value,
        createdAt: DateTime.utc(2026, 11),
        system: system,
        duelsSince: duelsSince,
      ),
    );
    for (var i = 1; i <= members; i++) {
      groups.seedMembership(
        GroupMembership.fromStored(
          id: GroupMembershipId(
            '00000000-0000-4000-9000-${i.toString().padLeft(12, '0')}',
          ),
          groupId: _groupId,
          userId: _user(i),
          role: i == 1 ? GroupRole.owner : GroupRole.member,
          joinedAt: joinedAt == null ? _utc(12, 1) : joinedAt[i - 1],
        ),
      );
    }
  }

  final InMemoryGroupRepository groups = InMemoryGroupRepository();
  final _Store store = _Store();
  final _Fixtures fixtures = _Fixtures();
  final _Settlement settlement = _Settlement();
  final _Totals totals = _Totals();
  final _Ids ids = _Ids();

  /// A match that kicks off at [kickoff]; [points] is user number -> points.
  void match(
    String id,
    DateTime kickoff, {
    bool settled = true,
    Map<int, int> points = const <int, int>{},
  }) {
    fixtures.kickoffs[id] = kickoff;
    if (settled) {
      settlement.settled.add(id);
    }
    totals.points[id] = <String, int>{
      for (final MapEntry<int, int> entry in points.entries)
        _user(entry.key).value: entry.value,
    };
  }

  Future<Result<int>> run(
    DateTime now, {
    GroupId group = _groupId,
    int maxDaysPerRun = 60,
  }) => SettleGroupDuel(
    groups: groups,
    store: store,
    fixtureReader: fixtures,
    settlementReader: settlement,
    totalsReader: totals,
    idGenerator: ids,
    maxDaysPerRun: maxDaysPerRun,
  )(group: group, now: now);
}

int _count(Result<int> result) => switch (result) {
  Ok<int>(:final value) => value,
  Err<int>(:final error) => fail('unexpected error: ${error.code}'),
};

AppError _error(Result<int> result) => switch (result) {
  Ok<int>(:final value) => fail('expected an error, got $value'),
  Err<int>(:final error) => error,
};

List<(String, String, int, int, GroupDuelResult)> _pairs(
  GroupDuelDayWrite write,
) => [
  for (final GroupDuelPairWrite pair in write.pairs)
    (
      pair.first.value,
      pair.second.value,
      pair.firstPoints,
      pair.secondPoints,
      pair.result,
    ),
];

List<String> _names(Iterable<UserId> users) => [
  for (final UserId user in users) user.value,
];

void main() {
  group('a day that is not over', () {
    test('writes nothing and reads nothing', () async {
      final world = _World()..match('f-1', _utc(12, 2, 15), points: {1: 5});

      final result = await world.run(_utc(12, 2, 23));

      expect(_count(result), 0);
      expect(world.store.writes, isEmpty);
      expect(world.fixtures.calls, 0);
    });
  });

  group('the first day of a group', () {
    test('opens the first cycle and is decided from the points', () async {
      final world = _World()
        ..match('f-1', _utc(12, 2, 15), points: {1: 5, 6: 3, 2: 4, 5: 4});

      final result = await world.run(_dueAfter(2));

      expect(_count(result), 1);
      final GroupDuelDayWrite write = world.store.writes.single;
      expect(write.status, GroupDuelDayStatus.settled);
      expect(write.day, _day(12, 2));
      expect(write.dayNo, 0);
      expect(write.resting, isNull);
      final GroupDuelNewCycle? cycle = write.newCycle;
      expect(cycle, isNotNull);
      expect(cycle!.cycleNo, 1);
      expect(cycle.startsOn, _day(12, 2));
      expect(write.cycleId, cycle.id);
      expect(
        _names(cycle.roster),
        unorderedEquals(['u-01', 'u-02', 'u-03', 'u-04', 'u-05', 'u-06']),
      );
      // Members with no points that day have 0, and level points draw.
      expect(_pairs(write), [
        ('u-01', 'u-06', 5, 3, GroupDuelResult.firstWins),
        ('u-02', 'u-05', 4, 4, GroupDuelResult.draw),
        ('u-03', 'u-04', 0, 0, GroupDuelResult.draw),
      ]);
      expect(
        _names(world.settlement.playersSeen.single),
        unorderedEquals(_names(cycle.roster)),
      );
      expect(world.totals.asked.single, ['f-1']);
    });

    test('a day with no match is cancelled and takes no number', () async {
      final world = _World()..match('f-1', _utc(12, 3, 15), points: {1: 2});

      final result = await world.run(_dueAfter(3));

      expect(_count(result), 2);
      final GroupDuelDayWrite first = world.store.writes[0];
      final GroupDuelDayWrite second = world.store.writes[1];
      expect(first.day, _day(12, 2));
      expect(first.status, GroupDuelDayStatus.cancelled);
      expect(first.dayNo, isNull);
      expect(first.pairs, isEmpty);
      expect(first.newCycle, isNotNull);
      expect(second.day, _day(12, 3));
      expect(second.status, GroupDuelDayStatus.settled);
      expect(second.dayNo, 0);
      expect(second.newCycle, isNull);
      expect(second.cycleId, first.cycleId);
    });

    test('is not written while the group has fewer than six members', () async {
      final world = _World(members: 5)
        ..match('f-1', _utc(12, 2, 15), points: {1: 5});

      final result = await world.run(_utc(12, 20));

      expect(_count(result), 0);
      expect(world.store.writes, isEmpty);
      expect(world.fixtures.calls, 0);
    });
  });

  group('a group moved to duels', () {
    test('starts the day after the move, not on the old first day', () async {
      // Six members since December 1, moved to duels on December 5.
      final world = _World(duelsSince: _utc(12, 5, 9))
        ..match('f-1', _utc(12, 2, 15), points: {1: 9})
        ..match('f-2', _utc(12, 6, 15), points: {1: 5, 6: 3});

      final result = await world.run(_dueAfter(6));

      expect(_count(result), 1);
      final GroupDuelDayWrite write = world.store.writes.single;
      expect(write.day, _day(12, 6));
      expect(write.newCycle!.startsOn, _day(12, 6));
      // The matches of the days before the move are not read.
      expect(world.fixtures.calls, 1);
    });

    test('a move before the sixth member joined changes nothing', () async {
      final world = _World(duelsSince: _utc(11, 20, 9))
        ..match('f-1', _utc(12, 2, 15), points: {1: 5});

      final result = await world.run(_dueAfter(2));

      expect(_count(result), 1);
      expect(world.store.writes.single.day, _day(12, 2));
    });
  });

  group('who plays', () {
    test('a member who joined after the cycle began waits', () async {
      final world = _World(
        members: 7,
        joinedAt: [for (var i = 0; i < 6; i++) _utc(12, 1), _utc(12, 2, 12)],
      )..match('f-1', _utc(12, 2, 15), points: {1: 1});

      await world.run(_dueAfter(2));

      final GroupDuelDayWrite write = world.store.writes.single;
      expect(_names(write.newCycle!.roster), isNot(contains('u-07')));
      expect(write.newCycle!.roster, hasLength(6));
      expect(write.pairs, hasLength(3));
    });

    test('with an odd roster one member rests', () async {
      final world = _World(members: 7)
        ..match('f-1', _utc(12, 2, 15), points: {1: 1});

      await world.run(_dueAfter(2));

      final GroupDuelDayWrite write = world.store.writes.single;
      expect(write.newCycle!.roster, hasLength(7));
      expect(write.pairs, hasLength(3));
      expect(write.resting, isNotNull);
      final Set<String> playing = <String>{
        for (final GroupDuelPairWrite pair in write.pairs) ...[
          pair.first.value,
          pair.second.value,
        ],
      };
      expect(playing, isNot(contains(write.resting!.value)));
    });
  });

  group('a match that is not settled', () {
    test('holds the day back, then the day goes on without it', () async {
      final world = _World()
        ..match('f-1', _utc(12, 2, 15), points: {1: 2})
        ..match('f-2', _utc(12, 2, 16), settled: false, points: {1: 9});

      expect(_count(await world.run(_utc(12, 3, 12))), 0);
      expect(world.store.writes, isEmpty);

      final result = await world.run(_utc(12, 4, 21));

      expect(_count(result), 2);
      final GroupDuelDayWrite played = world.store.writes[0];
      expect(played.status, GroupDuelDayStatus.settled);
      expect(_pairs(played).first, (
        'u-01',
        'u-06',
        2,
        0,
        GroupDuelResult.firstWins,
      ));
      // Only the settled match counts.
      expect(world.totals.asked.last, ['f-1']);
      final GroupDuelDayWrite next = world.store.writes[1];
      expect(next.day, _day(12, 3));
      expect(next.status, GroupDuelDayStatus.cancelled);
    });
  });

  group('catching up', () {
    test('settles the days in order and then opens the next cycle', () async {
      final world = _World();
      for (var d = 2; d <= 6; d++) {
        world.match('f-$d', _utc(12, d, 15), points: {1: d});
      }

      expect(_count(await world.run(_dueAfter(6))), 5);

      final List<GroupDuelDayWrite> days = world.store.writes;
      expect([for (final w in days) w.dayNo], [0, 1, 2, 3, 4]);
      expect(
        [for (final w in days) w.day],
        [for (var d = 2; d <= 6; d++) _day(12, d)],
      );
      expect({for (final w in days) w.cycleId}, hasLength(1));
      expect(
        [for (final w in days) w.newCycle != null],
        [true, false, false, false, false],
      );
      // Everyone meets everyone: u-01 has five different opponents.
      final Set<String> opponents = <String>{
        for (final GroupDuelDayWrite w in days)
          for (final GroupDuelPairWrite p in w.pairs)
            if (p.first.value == 'u-01')
              p.second.value
            else if (p.second.value == 'u-01')
              p.first.value,
      };
      expect(opponents, hasLength(5));

      // The cycle is complete: the next day opens cycle 2.
      world.match('f-7', _utc(12, 7, 15), points: {2: 3});
      expect(_count(await world.run(_dueAfter(7))), 1);
      final GroupDuelDayWrite opener = world.store.writes.last;
      expect(opener.day, _day(12, 7));
      expect(opener.dayNo, 0);
      expect(opener.newCycle!.cycleNo, 2);
      expect(opener.newCycle!.startsOn, _day(12, 7));
      expect(opener.cycleId, isNot(days.first.cycleId));

      // A second run at the same time has nothing left to do.
      expect(_count(await world.run(_dueAfter(7))), 0);
      expect(world.store.writes, hasLength(6));
    });

    test('writes at most maxDaysPerRun days and goes on next run', () async {
      final world = _World();
      for (var d = 2; d <= 6; d++) {
        world.match('f-$d', _utc(12, d, 15), points: {1: d});
      }

      expect(_count(await world.run(_dueAfter(6), maxDaysPerRun: 2)), 2);
      expect(_count(await world.run(_dueAfter(6), maxDaysPerRun: 2)), 2);
      expect(_count(await world.run(_dueAfter(6), maxDaysPerRun: 2)), 1);

      expect([for (final w in world.store.writes) w.dayNo], [0, 1, 2, 3, 4]);
    });
  });

  group('refusals and failures', () {
    test('a group that does not play duels is refused', () async {
      final world = _World(system: GroupSystem.monthly);

      final error = _error(await world.run(_utc(12, 20)));

      expect(error.kind, ErrorKind.invariant);
      expect(error.code, 'group_duel.not_a_duels_group');
      expect(world.store.writes, isEmpty);
    });

    test('a group that does not exist is refused', () async {
      final world = _World();

      final error = _error(
        await world.run(
          _utc(12, 20),
          group: const GroupId('99999999-9999-9999-9999-999999999999'),
        ),
      );

      expect(error.code, 'group_duel.group_not_found');
    });

    test('a day another run wrote first ends the run without error', () async {
      final world = _World()..match('f-1', _utc(12, 2, 15), points: {1: 5});
      world.store.writeFailure = const AppError.invariant(
        'group_duel.day_exists',
        'The day is written.',
      );

      expect(_count(await world.run(_dueAfter(2))), 0);
    });

    test('any other refusal of the store is returned', () async {
      final world = _World()..match('f-1', _utc(12, 2, 15), points: {1: 5});
      world.store.writeFailure = const AppError.invariant(
        'group_duel.write_refused',
        'The database refused the day.',
      );

      final error = _error(await world.run(_dueAfter(2)));

      expect(error.code, 'group_duel.write_refused');
      expect(world.store.writes, isEmpty);
    });

    test('a failed read is returned and nothing is written', () async {
      final world = _World()..match('f-1', _utc(12, 2, 15), points: {1: 5});

      world.store.stateFailure = const AppError.transient('db.down', 'down');
      expect(_error(await world.run(_dueAfter(2))).code, 'db.down');
      world.store.stateFailure = null;

      world.fixtures.failure = const AppError.transient('db.fixtures', 'down');
      expect(_error(await world.run(_dueAfter(2))).code, 'db.fixtures');
      world.fixtures.failure = null;

      world.settlement.failure = const AppError.transient('db.settle', 'down');
      final error = _error(await world.run(_dueAfter(2)));
      expect(error.kind, ErrorKind.transient);
      expect(error.code, 'db.settle');
      expect(world.store.writes, isEmpty);
    });
  });
}
