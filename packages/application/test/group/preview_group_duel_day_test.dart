/// Today's duels before they are decided (sqd10m): the same pairs the
/// settlement would write, and nothing when it would write none.
library;

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../competition/fakes.dart' show userPrincipal;
import 'fakes.dart' show InMemoryGroupRepository;

const GroupId _group = GroupId('11111111-1111-1111-1111-111111111111');

UserId _user(int n) => UserId('4000000$n-1111-1111-1111-111111111111');

/// Noon in Riyadh on 16 December 2026.
final DateTime _noon = DateTime.utc(2026, 12, 16, 9);

final class _Days implements GroupDuelDayReader {
  @override
  Future<Result<GroupDuelDayRead?>> dayOf({
    required GroupId groupId,
    required DateTime day,
  }) async => const Result.ok(null);
}

final class _Store implements GroupDuelStore {
  @override
  Future<Result<GroupDuelState>> stateOf(GroupId groupId) async =>
      const Result.ok(GroupDuelState());

  @override
  Future<Result<void>> writeDay(GroupDuelDayWrite write) async =>
      throw StateError('a preview writes nothing');
}

final class _Fixtures implements WeekFixtureReader {
  _Fixtures(this.kickoffs);

  final List<DateTime> kickoffs;

  @override
  Future<Result<List<FixtureRef>>> fixturesBetween({
    required DateTime fromAt,
    required DateTime toAt,
  }) async => Result.ok(<FixtureRef>[
    for (final DateTime at in kickoffs)
      if (!at.isBefore(fromAt) && at.isBefore(toAt))
        const FixtureRef('71111111-1111-1111-1111-111111111111'),
  ]);
}

final class _Switches implements OwnerSwitches {
  _Switches({required this.on});

  final bool on;

  @override
  Future<Result<bool>> isOn(OwnerSwitch which) async => Result.ok(on);
}

Future<GroupDuelDayView?> _read({
  required List<DateTime> kickoffs,
  required DateTime since,
  bool on = true,
  bool upcoming = true,
}) async {
  final InMemoryGroupRepository groups = InMemoryGroupRepository()
    ..seedGroup(
      Group.fromStored(
        id: _group,
        ownerId: _user(1),
        name: 'Circle',
        inviteCode: (InviteCode.tryParse('ABCD23EFGH') as Ok<InviteCode>).value,
        createdAt: DateTime.utc(2026, 11),
        system: GroupSystem.duels,
        duelsSince: since,
      ),
    );
  for (var i = 1; i <= 6; i++) {
    groups.seedMembership(
      GroupMembership.fromStored(
        id: GroupMembershipId('6000000$i-1111-1111-1111-111111111111'),
        groupId: _group,
        userId: _user(i),
        role: i == 1 ? GroupRole.owner : GroupRole.member,
        joinedAt: DateTime.utc(2026, 12),
      ),
    );
  }
  final result =
      await GetGroupDuelDay(
        groups: groups,
        days: _Days(),
        store: _Store(),
        fixtureReader: _Fixtures(kickoffs),
        switches: _Switches(on: on),
        now: () => _noon,
      )(
        principal: userPrincipal(_user(1).value),
        groupId: _group.value,
        day: '2026-12-16',
        upcoming: upcoming,
      );
  return (result as Ok<GroupDuelDayView?>).value;
}

void main() {
  final DateTime today = DateTime.utc(2026, 12, 16, 15);
  final DateTime yesterday = DateTime.utc(2026, 12, 15, 15);
  final DateTime since14 = DateTime.utc(2026, 12, 14, 9);
  final DateTime since15 = DateTime.utc(2026, 12, 15, 9);

  test('the first day of a new cycle names every pair', () async {
    final GroupDuelDayView view = (await _read(
      kickoffs: <DateTime>[today],
      since: since15,
    ))!;

    expect(view.status, isNull);
    expect(view.dayNo, 0);
    expect(view.duels, hasLength(3));
  });

  test('a day still waiting with matches moves the turn on', () async {
    final GroupDuelDayView view = (await _read(
      kickoffs: <DateTime>[yesterday, today],
      since: since14,
    ))!;

    expect(view.dayNo, 1);
  });

  test('nothing with the switch off, no match, or not asked', () async {
    expect(
      await _read(kickoffs: <DateTime>[today], since: since15, on: false),
      isNull,
    );
    expect(await _read(kickoffs: <DateTime>[], since: since15), isNull);
    expect(
      await _read(kickoffs: <DateTime>[today], since: since15, upcoming: false),
      isNull,
    );
  });
}
