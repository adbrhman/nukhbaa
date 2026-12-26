/// The season plan: the draw of twelve, the guaranteed seats, promotion.
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

List<UserId> _players(int n) => [
  for (var i = 0; i < n; i++)
    UserId('00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}'),
];

void main() {
  test('sixteen cup groups of twelve, the rest in order below', () {
    final order = _players(217);
    final groups = H2hSeasonPlan.draw(order);

    expect(groups, hasLength(19));
    expect(
      [for (final g in groups) g.seats.length],
      [...List<int>.filled(16, 12), 12, 12, 1],
    );
    expect(groups[8].division, H2hDivision.first);
    expect(groups[9].division, H2hDivision.second);
    expect(groups[9].groupIndex, 0);
    expect(groups[16].groupIndex, H2hSeasonPlan.firstLowerIndex);
    expect(groups[16].seats.first.userId, order[192]);
    expect(groups.every((g) => g.capacity == 12), isTrue);
  });

  test('a guaranteed player takes a cup seat from the bottom', () {
    final order = _players(216);
    final groups = H2hSeasonPlan.draw(order, guaranteed: {order.last});
    final cup = <UserId>{
      for (final g in groups.take(16))
        for (final s in g.seats) s.userId,
    };

    expect(cup, hasLength(192));
    expect(cup, contains(order.last));
    expect(cup, isNot(contains(order[191])));
  });

  test('the plan opens with January, which alone has reserves', () {
    expect(H2hSeasonPlan.appliesTo(DateTime.utc(2026, 12)), isFalse);
    expect(H2hSeasonPlan.appliesTo(DateTime.utc(2027)), isTrue);
    expect(H2hSeasonPlan.reservesIn(DateTime.utc(2027)), isTrue);
    expect(H2hSeasonPlan.reservesIn(DateTime.utc(2027, 2)), isFalse);
    expect(H2hSeasonPlan.groupSizeOf(DateTime.utc(2026, 12)), 20);
    expect(H2hSeasonPlan.groupSizeOf(DateTime.utc(2027)), 12);
    expect(H2hSeasonPlan.firstLowerIndex, 7);
  });
}
