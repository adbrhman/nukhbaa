/// Script 385 (NK385_01, owner 2026-11-30): from the December 2026 draw the
/// players after the elite groups are dealt over the extra groups like a
/// snake (`snakeRest`), twenty to a group, the last group with the rest.
/// Without the flag the rest is cut twenty at a time as before.
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

List<UserId> _players(int count) => [
  for (var i = 0; i < count; i++)
    UserId('00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}'),
];

List<H2hDrawGroup> _december(List<UserId> order, {bool snake = true}) =>
    H2hLeaguePolicy.eliteDraw(
      order,
      eliteGroupCount: H2hLeaguePolicy.fairGroups,
      snakeRest: snake,
    );

/// The 0-based positions in [order] of the players of [group].
List<int> _positions(H2hDrawGroup group, List<UserId> order) => [
  for (final seat in group.seats) order.indexOf(seat.userId),
];

List<H2hDrawGroup> _extras(List<H2hDrawGroup> groups) => [
  for (final g in groups)
    if (g.division == H2hDivision.second) g,
];

void main() {
  group('eliteDraw with snakeRest', () {
    test('191 players: eight groups of 20, then an extra group of 20 and '
        'a last one of 11 that does not wait', () {
      final groups = _december(_players(191));

      expect(
        [
          for (final g in groups)
            (g.division, g.groupIndex, g.seats.length, g.capacity, g.waiting),
        ],
        [
          for (var i = 0; i < 8; i++) (H2hDivision.first, i, 20, 20, false),
          (H2hDivision.second, 0, 20, 20, false),
          (H2hDivision.second, 1, 11, 20, false),
        ],
      );
    });

    test('the rest is dealt as a snake: 200 players, two extra groups', () {
      final order = _players(200);

      final extras = _extras(_december(order));

      // 160 and 161 go to groups 9 and 10, 162 and 163 back, and so on.
      expect(_positions(extras[0], order).take(4), [160, 163, 164, 167]);
      expect(_positions(extras[1], order).take(4), [161, 162, 165, 166]);
    });

    test('the first two of the rest open the first two extra groups', () {
      final order = _players(191);

      final extras = _extras(_december(order));

      expect(_positions(extras[0], order).first, 160);
      expect(_positions(extras[1], order).first, 161);
    });

    test(
      'everyone is seated once and the slots of a group are 0 .. size-1',
      () {
        final order = _players(248);

        final groups = _december(order);

        final seated = <UserId>{
          for (final g in groups)
            for (final s in g.seats) s.userId,
        };
        expect(seated, hasLength(248));
        for (final g in groups) {
          expect([for (final s in g.seats) s.slot]..sort(), [
            for (var i = 0; i < g.seats.length; i++) i,
          ]);
        }
      },
    );

    test('a single player left at the end joins the group before him', () {
      final groups = _extras(_december(_players(181)));

      expect(groups, hasLength(1));
      expect(groups.single.seats, hasLength(21));
      expect(groups.single.capacity, 22);
      expect(groups.single.waiting, isFalse);
    });

    test('fewer than twenty left is one extra group that plays', () {
      final groups = _extras(_december(_players(170)));

      expect(groups, hasLength(1));
      expect(groups.single.seats, hasLength(10));
      expect(groups.single.capacity, 20);
      expect(groups.single.waiting, isFalse);
    });

    test('exactly 160 players leave no extra group', () {
      expect(_extras(_december(_players(160))), isEmpty);
    });

    test('without the flag the rest is cut twenty at a time in order', () {
      final order = _players(191);

      final extras = _extras(_december(order, snake: false));

      expect(extras, hasLength(2));
      expect(_positions(extras[0], order), [for (var i = 160; i < 180; i++) i]);
      expect(_positions(extras[1], order), [for (var i = 180; i < 191; i++) i]);
    });
  });
}
