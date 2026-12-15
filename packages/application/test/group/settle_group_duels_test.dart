import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart' show InMemoryGroupRepository, sampleCode;

// NKsqd08c3b
const GroupId _g1 = GroupId('11111111-1111-1111-1111-111111111111');
const GroupId _g2 = GroupId('22222222-2222-2222-2222-222222222222');
const GroupId _g3 = GroupId('33333333-3333-3333-3333-333333333333');

/// A group the directory lists that the repository no longer has.
const GroupId _gone = GroupId('99999999-9999-9999-9999-999999999999');

const AppError _down = AppError.transient('db.down', 'The store is down.');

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

/// A store for several groups: each group has its own cycles and days.
final class _Store implements GroupDuelStore {
  final Map<String, List<GroupDuelDayWrite>> writes =
      <String, List<GroupDuelDayWrite>>{};
  final Map<String, List<GroupDuelNewCycle>> cycles =
      <String, List<GroupDuelNewCycle>>{};

  /// A group whose state cannot be read, by group id.
  final Map<String, AppError> stateFailures = <String, AppError>{};

  /// The group of every `stateOf` call, in order.
  final List<String> stateCalls = <String>[];

  List<GroupDuelDayWrite> of(GroupId group) =>
      writes[group.value] ?? const <GroupDuelDayWrite>[];

  @override
  Future<Result<GroupDuelState>> stateOf(GroupId groupId) async {
    stateCalls.add(groupId.value);
    final AppError? failure = stateFailures[groupId.value];
    if (failure != null) {
      return Result.err(failure);
    }
    final List<GroupDuelNewCycle> opened =
        cycles[groupId.value] ?? const <GroupDuelNewCycle>[];
    final List<GroupDuelDayWrite> days = of(groupId);
    if (opened.isEmpty) {
      return const Result.ok(GroupDuelState());
    }
    final GroupDuelNewCycle cycle = opened.last;
    return Result.ok(
      GroupDuelState(
        cycle: GroupDuelCycleState(
          id: cycle.id,
          cycleNo: cycle.cycleNo,
          startsOn: cycle.startsOn,
          roster: cycle.roster,
          settledDays: days
              .where(
                (w) =>
                    w.cycleId == cycle.id &&
                    w.status == GroupDuelDayStatus.settled,
              )
              .length,
        ),
        lastDay: days.isEmpty ? null : days.last.day,
      ),
    );
  }

  @override
  Future<Result<void>> writeDay(GroupDuelDayWrite write) async {
    final List<GroupDuelDayWrite> days = writes.putIfAbsent(
      write.groupId.value,
      () => <GroupDuelDayWrite>[],
    );
    if (days.any((w) => w.day == write.day)) {
      return const Result.err(
        AppError.invariant('group_duel.day_exists', 'The day is written.'),
      );
    }
    final GroupDuelNewCycle? opened = write.newCycle;
    if (opened != null) {
      cycles
          .putIfAbsent(write.groupId.value, () => <GroupDuelNewCycle>[])
          .add(opened);
    }
    days.add(write);
    return const Result.ok(null);
  }
}

final class _Fixtures implements WeekFixtureReader {
  final Map<String, DateTime> kickoffs = <String, DateTime>{};

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async => Result.ok(<FixtureRef>[
    for (final MapEntry<String, DateTime> entry in kickoffs.entries)
      if (!entry.value.isBefore(fromAt) && entry.value.isBefore(toAt))
        FixtureRef(entry.key),
  ]);
}

final class _Settlement implements FixtureSettlementReader {
  final Set<String> settled = <String>{};

  @override
  Future<Result<Set<FixtureRef>>> settledAmong({
    required List<FixtureRef> fixtures,
    required List<UserId> players,
  }) async => Result.ok(<FixtureRef>{
    for (final FixtureRef fixture in fixtures)
      if (settled.contains(fixture.value)) fixture,
  });
}

final class _Totals implements WeekTotalsReader {
  /// fixture id -> user id -> the points the user's prediction scored.
  final Map<String, Map<String, int>> points = <String, Map<String, int>>{};

  @override
  Future<Result<List<WeekPlayerTotals>>> totalsByUser(
    List<FixtureRef> fixtures,
  ) async {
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

final class _Directory implements GroupDuelDirectory {
  _Directory(Iterable<GroupId> listed) : ids = List<GroupId>.of(listed);

  /// What the directory lists, in order.
  final List<GroupId> ids;
  AppError? failure;
  int listings = 0;

  @override
  Future<Result<List<GroupId>>> duelsGroups() async {
    listings++;
    final AppError? error = failure;
    if (error != null) {
      return Result.err(error);
    }
    return Result.ok(List<GroupId>.of(ids));
  }
}

// NKsqd08g2
/// The owners' switches in memory: [off] holds those turned off, and every
/// switch a run asked for is kept.
final class _Switches implements OwnerSwitches {
  final Set<OwnerSwitch> off = <OwnerSwitch>{};
  final List<OwnerSwitch> asked = <OwnerSwitch>[];
  AppError? failure;

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async {
    asked.add(which);
    final AppError? error = failure;
    if (error != null) {
      return Result.err(error);
    }
    return Result.ok(!off.contains(which));
  }
}

/// Groups of six members who all joined on 1 December, and one settled match
/// on Riyadh day 2 December that members 1 and 6 scored in.
final class _World {
  _World({List<GroupId> seeded = const <GroupId>[_g1, _g2, _g3]})
    : directory = _Directory(seeded) {
    var membership = 0;
    for (final GroupId id in seeded) {
      groups.seedGroup(
        Group.fromStored(
          id: id,
          ownerId: _user(1),
          name: 'The Circle',
          inviteCode: (InviteCode.tryParse(sampleCode) as Ok<InviteCode>).value,
          createdAt: DateTime.utc(2026, 11),
          system: GroupSystem.duels,
        ),
      );
      for (var i = 1; i <= 6; i++) {
        membership++;
        groups.seedMembership(
          GroupMembership.fromStored(
            id: GroupMembershipId(
              '00000000-0000-4000-9000-${membership.toString().padLeft(12, '0')}',
            ),
            groupId: id,
            userId: _user(i),
            role: i == 1 ? GroupRole.owner : GroupRole.member,
            joinedAt: _utc(12, 1),
          ),
        );
      }
    }
    fixtures.kickoffs['f-1'] = _utc(12, 2, 15);
    settlement.settled.add('f-1');
    totals.points['f-1'] = <String, int>{_user(1).value: 5, _user(6).value: 3};
  }

  final InMemoryGroupRepository groups = InMemoryGroupRepository();
  final _Store store = _Store();
  final _Fixtures fixtures = _Fixtures();
  final _Settlement settlement = _Settlement();
  final _Totals totals = _Totals();
  final _Ids ids = _Ids();
  final _Directory directory;
  final _Switches switches = _Switches();

  Future<Result<GroupDuelSettleRun>> run(DateTime now) => SettleGroupDuels(
    directory: directory,
    switches: switches,
    settle: SettleGroupDuel(
      groups: groups,
      store: store,
      fixtureReader: fixtures,
      settlementReader: settlement,
      totalsReader: totals,
      idGenerator: ids,
    ),
  )(now: now);
}

GroupDuelSettleRun _ok(Result<GroupDuelSettleRun> result) => switch (result) {
  Ok<GroupDuelSettleRun>(:final value) => value,
  Err<GroupDuelSettleRun>(:final error) => fail(
    'unexpected error: ${error.code}',
  ),
};

AppError _error(Result<GroupDuelSettleRun> result) => switch (result) {
  Ok<GroupDuelSettleRun>() => fail('expected an error'),
  Err<GroupDuelSettleRun>(:final error) => error,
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

void main() {
  group('the groups of a run', () {
    test('no duels group: nothing is read and nothing is written', () async {
      final world = _World(seeded: const <GroupId>[]);

      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.groups, 0);
      expect(run.daysWritten, 0);
      expect(run.failures, isEmpty);
      expect(world.store.stateCalls, isEmpty);
      expect(world.store.writes, isEmpty);
    });

    test('every group is settled as of the same moment', () async {
      final world = _World();

      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.groups, 3);
      expect(run.daysWritten, 3);
      expect(run.failures, isEmpty);
      for (final GroupId id in <GroupId>[_g1, _g2, _g3]) {
        final GroupDuelDayWrite write = world.store.of(id).single;
        expect(write.groupId, id);
        expect(write.status, GroupDuelDayStatus.settled);
        expect(write.day, _day(12, 2));
      }
      // The directory's order is the order of the walk.
      expect(world.store.stateCalls.toSet().toList(), [
        _g1.value,
        _g2.value,
        _g3.value,
      ]);
      expect(_pairs(world.store.of(_g1).single), [
        ('u-01', 'u-06', 5, 3, GroupDuelResult.firstWins),
        ('u-02', 'u-05', 0, 0, GroupDuelResult.draw),
        ('u-03', 'u-04', 0, 0, GroupDuelResult.draw),
      ]);
    });

    test('a day that is not over is visited and not written', () async {
      final world = _World();

      final run = _ok(await world.run(_utc(12, 2, 23)));

      expect(run.groups, 3);
      expect(run.daysWritten, 0);
      expect(run.failures, isEmpty);
      expect(world.store.writes, isEmpty);
    });

    test('a second run at the same moment writes nothing more', () async {
      final world = _World();
      await world.run(_dueAfter(2));

      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.groups, 3);
      expect(run.daysWritten, 0);
      expect(run.failures, isEmpty);
      expect(world.store.of(_g1), hasLength(1));
      expect(world.store.of(_g2), hasLength(1));
      expect(world.store.of(_g3), hasLength(1));
    });
  });

  group('a group that is stuck', () {
    test('does not stop the groups after it', () async {
      final world = _World();
      world.store.stateFailures[_g2.value] = _down;

      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.groups, 3);
      expect(run.daysWritten, 2);
      expect(run.failures.keys, [_g2]);
      expect(run.failures[_g2]!.code, 'db.down');
      expect(world.store.of(_g1), hasLength(1));
      expect(world.store.of(_g2), isEmpty);
      expect(world.store.of(_g3), hasLength(1));
    });

    test('is met again by the next run', () async {
      final world = _World();
      world.store.stateFailures[_g2.value] = _down;
      await world.run(_dueAfter(2));
      world.store.stateFailures.remove(_g2.value);

      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.daysWritten, 1);
      expect(run.failures, isEmpty);
      expect(world.store.of(_g2).single.day, _day(12, 2));
      expect(world.store.of(_g1), hasLength(1));
      expect(world.store.of(_g3), hasLength(1));
    });

    test('a group deleted since the list was made is reported', () async {
      final world = _World();
      world.directory.ids.insert(1, _gone);

      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.groups, 4);
      expect(run.daysWritten, 3);
      expect(run.failures.keys, [_gone]);
      expect(run.failures[_gone]!.code, 'group_duel.group_not_found');
      expect(world.store.of(_g1), hasLength(1));
      expect(world.store.of(_g2), hasLength(1));
      expect(world.store.of(_g3), hasLength(1));
    });

    test('the report of the failures cannot be changed', () async {
      final world = _World();
      world.store.stateFailures[_g1.value] = _down;

      final run = _ok(await world.run(_dueAfter(2)));

      expect(() => run.failures[_g3] = _down, throwsUnsupportedError);
    });
  });

  group('the directory', () {
    test('that cannot be read fails the run and reads nothing', () async {
      final world = _World();
      world.directory.failure = _down;

      final error = _error(await world.run(_dueAfter(2)));

      expect(error.code, 'db.down');
      expect(world.store.stateCalls, isEmpty);
      expect(world.store.writes, isEmpty);
    });
  });

  // NKsqd08g2
  group('the group_duels switch of the owners', () {
    test('off: the directory is not read and nothing is written', () async {
      final world = _World();
      world.switches.off.add(OwnerSwitch.groupDuels);

      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.groups, 0);
      expect(run.daysWritten, 0);
      expect(run.failures, isEmpty);
      expect(world.switches.asked, [OwnerSwitch.groupDuels]);
      expect(world.directory.listings, 0);
      expect(world.store.stateCalls, isEmpty);
      expect(world.store.writes, isEmpty);
    });

    test('read on every run: on again, the held days are settled', () async {
      final world = _World();
      world.switches.off.add(OwnerSwitch.groupDuels);
      _ok(await world.run(_dueAfter(2)));

      world.switches.off.remove(OwnerSwitch.groupDuels);
      final run = _ok(await world.run(_dueAfter(2)));

      expect(run.groups, 3);
      expect(run.daysWritten, 3);
      expect(world.directory.listings, 1);
      expect(world.switches.asked, [
        OwnerSwitch.groupDuels,
        OwnerSwitch.groupDuels,
      ]);
    });

    test('that cannot be read fails the run and reads nothing', () async {
      final world = _World();
      world.switches.failure = _down;

      final error = _error(await world.run(_dueAfter(2)));

      expect(error.code, 'db.down');
      expect(world.directory.listings, 0);
      expect(world.store.stateCalls, isEmpty);
      expect(world.store.writes, isEmpty);
    });
  });
}
