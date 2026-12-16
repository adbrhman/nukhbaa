import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08c1
const _group = GroupId('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');

GroupMembership _member(int number, DateTime joinedAt) {
  final tag = number.toString().padLeft(2, '0');
  return GroupMembership.fromStored(
    id: GroupMembershipId('00000000-0000-0000-0000-0000000000$tag'),
    groupId: _group,
    userId: UserId('u-$tag'),
    role: number == 1 ? GroupRole.owner : GroupRole.member,
    joinedAt: joinedAt,
  );
}

List<GroupMembership> _members(List<DateTime> joinedAt) => [
  for (var i = 0; i < joinedAt.length; i++) _member(i + 1, joinedAt[i]),
];

/// Five members who joined long ago and a sixth who joined at [sixth].
List<GroupMembership> _sixAt(DateTime sixth) =>
    _members([for (var i = 0; i < 5; i++) DateTime.utc(2026, 12, 1), sixth]);

DateTime _utc(int month, int day, [int hour = 0, int minute = 0]) =>
    DateTime.utc(2026, month, day, hour, minute);

DateTime _day(int month, int day) => DateTime.utc(2026, month, day);

DateTime? _first(List<GroupMembership> members, {DateTime? lastDay}) =>
    GroupDuelSchedulePolicy.firstDay(members: members, lastDay: lastDay);

GroupDuelDayReadiness _readiness({
  required DateTime now,
  required int fixtures,
  required int settled,
}) {
  final result = GroupDuelSchedulePolicy.readiness(
    day: _day(12, 15),
    now: now,
    fixtures: fixtures,
    settledFixtures: settled,
  );
  return switch (result) {
    Ok<GroupDuelDayReadiness>(:final value) => value,
    Err<GroupDuelDayReadiness>(:final error) => fail(
      'unexpected error: ${error.code}',
    ),
  };
}

void main() {
  group('the Riyadh day', () {
    test('runs from 21:00 UTC to 21:00 UTC', () {
      expect(GroupDuelSchedulePolicy.dayOf(_utc(12, 14, 20, 59)), _day(12, 14));
      expect(GroupDuelSchedulePolicy.dayOf(_utc(12, 14, 21)), _day(12, 15));
      expect(GroupDuelSchedulePolicy.startOf(_day(12, 15)), _utc(12, 14, 21));
      expect(GroupDuelSchedulePolicy.endOf(_day(12, 15)), _utc(12, 15, 21));
    });

    test('rolls over a month and a year', () {
      expect(GroupDuelSchedulePolicy.nextDay(_day(12, 31)), DateTime.utc(2027));
      expect(
        GroupDuelSchedulePolicy.dayOf(_utc(12, 31, 21)),
        DateTime.utc(2027),
      );
      expect(GroupDuelSchedulePolicy.endOf(_day(12, 31)), _utc(12, 31, 21));
    });

    test('is due three hours after it ended', () {
      expect(
        GroupDuelSchedulePolicy.isDue(
          day: _day(12, 15),
          now: _utc(12, 15, 23, 59),
        ),
        isFalse,
      );
      expect(
        GroupDuelSchedulePolicy.isDue(day: _day(12, 15), now: _utc(12, 16)),
        isTrue,
      );
    });
  });

  group('the first day of a group', () {
    test('waits for the sixth member', () {
      final five = _members([for (var i = 0; i < 5; i++) _utc(12, 1)]);
      expect(_first(five), isNull);
      expect(_first(const <GroupMembership>[]), isNull);
    });

    test('is the day after the sixth member joined', () {
      expect(_first(_sixAt(_utc(12, 10, 9))), _day(12, 11));
      expect(_first(_sixAt(_utc(12, 10, 20))), _day(12, 11));
    });

    test('is the same day when he joined at its very first instant', () {
      expect(_first(_sixAt(_utc(12, 9, 21))), _day(12, 10));
      expect(_first(_sixAt(_utc(12, 10, 21))), _day(12, 11));
    });

    test('counts the sixth to join, not the last', () {
      final members = _members([
        for (var i = 0; i < 5; i++) _utc(12, 1),
        _utc(12, 5, 10),
        _utc(12, 20, 10),
      ]);
      expect(_first(members), _day(12, 6));
      expect(_first(members.reversed.toList()), _day(12, 6));
    });

    test('is not before the day after the last day written', () {
      final members = _sixAt(_utc(12, 5, 10));
      expect(_first(members, lastDay: _day(12, 2)), _day(12, 6));
      expect(_first(members, lastDay: _day(12, 20)), _day(12, 21));
      expect(_first(members, lastDay: _day(12, 31)), DateTime.utc(2027));
    });
  });

  group('a converted group', () {
    DateTime? first(DateTime since, {DateTime? lastDay}) =>
        GroupDuelSchedulePolicy.firstDay(
          members: _sixAt(_utc(12, 5, 10)),
          lastDay: lastDay,
          since: since,
        );

    test('starts the day after the conversion, in Riyadh time', () {
      expect(first(_utc(12, 16, 9)), _day(12, 17));
      expect(first(_utc(12, 16, 21)), _day(12, 18));
    });

    test('keeps the later of the conversion and the days written', () {
      expect(first(_utc(12, 16, 9), lastDay: _day(12, 20)), _day(12, 21));
      expect(first(_utc(12, 1, 9)), _day(12, 6));
    });
  });

  group('the roster of a cycle', () {
    test('holds the members who joined before the first day began', () {
      final members = _members([
        for (var i = 0; i < 6; i++) _utc(12, 1),
        _utc(12, 14, 21),
        _utc(12, 14, 21, 1),
      ]);
      final roster = GroupDuelSchedulePolicy.rosterOf(
        members: members,
        day: _day(12, 15),
      );
      expect(
        [for (final id in roster) id.value],
        ['u-01', 'u-02', 'u-03', 'u-04', 'u-05', 'u-06', 'u-07'],
      );
    });
  });

  group('a cycle is complete', () {
    test('after one day less than an even head count, or one per member', () {
      bool complete(int members, int days) =>
          GroupDuelSchedulePolicy.cycleComplete(
            memberCount: members,
            settledDays: days,
          );
      expect(complete(6, 4), isFalse);
      expect(complete(6, 5), isTrue);
      expect(complete(7, 6), isFalse);
      expect(complete(7, 7), isTrue);
      expect(complete(8, 7), isTrue);
    });
  });

  group('what to do with a day', () {
    test('waits until the day has been over for the grace', () {
      expect(
        _readiness(now: _utc(12, 15, 22), fixtures: 3, settled: 3),
        GroupDuelDayReadiness.wait,
      );
      expect(
        _readiness(now: _utc(12, 15, 22), fixtures: 0, settled: 0),
        GroupDuelDayReadiness.wait,
      );
    });

    test('cancels a day on which no match was played', () {
      expect(
        _readiness(now: _utc(12, 16, 1), fixtures: 0, settled: 0),
        GroupDuelDayReadiness.cancel,
      );
    });

    test('plays a day whose every match is settled', () {
      expect(
        _readiness(now: _utc(12, 16, 1), fixtures: 3, settled: 3),
        GroupDuelDayReadiness.play,
      );
    });

    test('waits for a match that is not settled yet', () {
      expect(
        _readiness(now: _utc(12, 16, 1), fixtures: 3, settled: 2),
        GroupDuelDayReadiness.wait,
      );
      expect(
        _readiness(now: _utc(12, 16, 1), fixtures: 3, settled: 0),
        GroupDuelDayReadiness.wait,
      );
      expect(
        _readiness(now: _utc(12, 17, 20, 59), fixtures: 3, settled: 2),
        GroupDuelDayReadiness.wait,
      );
    });

    test('stops waiting 48 hours after the day ended', () {
      expect(
        _readiness(now: _utc(12, 17, 21), fixtures: 3, settled: 2),
        GroupDuelDayReadiness.play,
      );
      expect(
        _readiness(now: _utc(12, 17, 21), fixtures: 3, settled: 0),
        GroupDuelDayReadiness.cancel,
      );
    });

    test('refuses counts no day can have', () {
      for (final counts in <(int, int)>[(1, 2), (-1, 0), (2, -1)]) {
        final result = GroupDuelSchedulePolicy.readiness(
          day: _day(12, 15),
          now: _utc(12, 16, 1),
          fixtures: counts.$1,
          settledFixtures: counts.$2,
        );
        expect(
          result,
          isA<Err<GroupDuelDayReadiness>>().having(
            (err) => err.error.code,
            'code',
            'group_duel.invalid_counts',
          ),
        );
      }
    });
  });
}
