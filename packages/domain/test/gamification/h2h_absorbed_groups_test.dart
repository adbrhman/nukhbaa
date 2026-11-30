/// Script 383 (NK383_01, owner 2026-11-30): from the December 2026 draw the
/// players the groups of twenty leave over need not make a small waiting
/// group: they are shared out, in order, over the full extra groups, up to 22
/// seats each (`absorbRest`). Without the flag the rest is cut twenty at a
/// time as before.
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

// NK383_02
List<UserId> _players(int count) => [
  for (var i = 0; i < count; i++)
    UserId('00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}'),
];

List<H2hDrawGroup> _december(int count, {bool absorb = true}) =>
    H2hLeaguePolicy.eliteDraw(
      _players(count),
      waitingRest: true,
      eliteGroupCount: H2hLeaguePolicy.fairGroups,
      absorbRest: absorb,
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
  group('eliteDraw with absorbRest', () {
    test('248 players: eight groups of 20, then four extra groups of 22', () {
      final groups = _december(248);

      expect(
        [
          for (final g in groups)
            (g.division, g.groupIndex, g.seats.length, g.capacity, g.waiting),
        ],
        [
          for (var i = 0; i < 8; i++) (H2hDivision.first, i, 20, 20, false),
          for (var i = 0; i < 4; i++) (H2hDivision.second, i, 22, 22, false),
        ],
      );
    });

    test('the 88 keep the order: 161st to 182nd is group 9, and so on', () {
      final order = _players(248);

      final groups = H2hLeaguePolicy.eliteDraw(
        order,
        waitingRest: true,
        eliteGroupCount: H2hLeaguePolicy.fairGroups,
        absorbRest: true,
      );
      final extras = _extras(groups);

      for (var i = 0; i < 4; i++) {
        expect(
          _positions(extras[i], order),
          List<int>.generate(22, (k) => 160 + 22 * i + k),
          reason: 'extra group $i',
        );
        expect([
          for (final s in extras[i].seats) s.slot,
        ], List<int>.generate(22, (k) => k));
      }
    });

    test('the four extra groups are numbered 9 to 12', () {
      final extras = _extras(_december(248));

      expect(
        [
          for (final g in extras)
            H2hLeaguePolicy.groupNumberOf(
              division: g.division,
              groupIndex: g.groupIndex,
              eliteGroupCount: H2hLeaguePolicy.fairGroups,
            ),
        ],
        [9, 10, 11, 12],
      );
    });

    test('three left over: one seat each for the first three groups', () {
      final extras = _extras(_december(243));

      expect([for (final g in extras) g.seats.length], [21, 21, 21, 20]);
      expect([for (final g in extras) g.capacity], [22, 22, 22, 20]);
      expect([for (final g in extras) g.waiting], [false, false, false, false]);
    });

    test('more left over than the groups can take stays a waiting group', () {
      final extras = _extras(_december(249));

      expect([for (final g in extras) g.seats.length], [20, 20, 20, 20, 9]);
      expect(
        [for (final g in extras) g.waiting],
        [false, false, false, false, true],
      );
      expect(extras.last.capacity, H2hLeaguePolicy.groupCapacity);
    });

    test('under one full group the rest still waits for its twentieth', () {
      final extras = _extras(_december(179));

      expect([for (final g in extras) g.seats.length], [19]);
      expect(extras.single.waiting, isTrue);
      expect(extras.single.capacity, H2hLeaguePolicy.groupCapacity);
    });

    test('a rest of exactly 100 is five groups of 20', () {
      final extras = _extras(_december(260));

      expect([for (final g in extras) g.seats.length], [20, 20, 20, 20, 20]);
      expect([for (final g in extras) g.capacity], [20, 20, 20, 20, 20]);
    });

    test('without absorbRest the 88 are cut as before: four of 20 and 8', () {
      final extras = _extras(_december(248, absorb: false));

      expect([for (final g in extras) g.seats.length], [20, 20, 20, 20, 8]);
      expect(extras.last.waiting, isTrue);
    });

    test('the eight elite groups are the same with or without it', () {
      final order = _players(248);

      List<List<int>> elite({required bool absorb}) => [
        for (final g in H2hLeaguePolicy.eliteDraw(
          order,
          waitingRest: true,
          eliteGroupCount: H2hLeaguePolicy.fairGroups,
          absorbRest: absorb,
        ).where((g) => g.division == H2hDivision.first))
          _positions(g, order),
      ];

      expect(elite(absorb: true), elite(absorb: false));
    });

    test('every player is seated exactly once', () {
      final seated = [
        for (final g in _december(248))
          for (final s in g.seats) s.userId,
      ];

      expect(seated, hasLength(248));
      expect(seated.toSet(), hasLength(248));
    });
  });
}
