import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08a
T _ok<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => fail('unexpected error: ${error.code}'),
};

String _code<T>(Result<T> result) => switch (result) {
  Ok<T>() => fail('expected an error'),
  Err<T>(:final error) => error.code,
};

List<UserId> _members(int count) => [
  for (var i = 1; i <= count; i++) UserId('u-${i.toString().padLeft(2, '0')}'),
];

GroupDuelDay _day(List<UserId> members, int index) =>
    _ok(GroupDuelPairingPolicy.dayOf(members: members, dayIndex: index));

void main() {
  test('a cycle is one day short of the even head count', () {
    expect(GroupDuelPairingPolicy.daysPerCycle(6), 5);
    expect(GroupDuelPairingPolicy.daysPerCycle(7), 7);
    expect(GroupDuelPairingPolicy.daysPerCycle(8), 7);
    expect(GroupDuelPairingPolicy.daysPerCycle(11), 11);
  });

  for (final count in <int>[6, 7, 8, 11, 12]) {
    test('with $count members everyone meets everyone once a cycle', () {
      final members = _members(count);
      final meetings = <String>{};
      final restedOn = <String>{};
      for (
        var index = 0;
        index < GroupDuelPairingPolicy.daysPerCycle(count);
        index++
      ) {
        final day = _day(members, index);
        final today = <String>[];
        for (final pair in day.pairs) {
          final ids = <String>[pair.first.value, pair.second.value]..sort();
          expect(
            meetings.add(ids.join('|')),
            isTrue,
            reason: 'day $index repeats ${ids.join(' vs ')}',
          );
          today.add(pair.first.value);
          today.add(pair.second.value);
        }
        final resting = day.resting;
        if (resting != null) {
          today.add(resting.value);
          restedOn.add(resting.value);
        }
        expect(today.toSet().length, count);
        expect(today.length, count);
        expect(resting == null, count.isEven);
      }
      expect(meetings.length, count * (count - 1) ~/ 2);
      expect(restedOn.length, count.isOdd ? count : 0);
    });
  }

  test('the cycle starts again after its last day', () {
    final members = _members(7);
    final first = _day(members, 0);
    final again = _day(members, GroupDuelPairingPolicy.daysPerCycle(7));
    expect(
      [for (final p in again.pairs) '${p.first.value}|${p.second.value}'],
      [for (final p in first.pairs) '${p.first.value}|${p.second.value}'],
    );
    expect(again.resting, first.resting);
  });

  test('the order the members are listed in changes nothing', () {
    final members = _members(8);
    final shuffled = members.reversed.toList();
    final a = _day(members, 3);
    final b = _day(shuffled, 3);
    expect(
      [for (final p in b.pairs) '${p.first.value}|${p.second.value}'],
      [for (final p in a.pairs) '${p.first.value}|${p.second.value}'],
    );
  });

  test('fewer than 6 members do not start', () {
    expect(
      _code(GroupDuelPairingPolicy.dayOf(members: _members(5), dayIndex: 0)),
      'group_duel.too_few_members',
    );
  });

  test('a member listed twice is refused', () {
    final members = [..._members(6), const UserId('u-01')];
    expect(
      _code(GroupDuelPairingPolicy.dayOf(members: members, dayIndex: 0)),
      'group_duel.duplicate_member',
    );
  });

  test('a negative day is refused', () {
    expect(
      _code(GroupDuelPairingPolicy.dayOf(members: _members(6), dayIndex: -1)),
      'group_duel.invalid_day',
    );
  });
}
