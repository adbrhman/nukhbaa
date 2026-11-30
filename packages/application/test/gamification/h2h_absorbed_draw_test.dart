/// Script 385 (NK385_01, owner 2026-11-30): the December 2026 draw through
/// the real `DrawH2hMonth`. The first 160 players fill the eight elite
/// groups of twenty (group 1 to 8, the only ones that reach the Elite Cup);
/// every player after them is dealt over the extra groups from group 9 like
/// a snake, as the elite ones are, twenty to a group: every group but the
/// last has twenty, the last has what is left and plays at once, it never
/// waits. November keeps its own draw. (Script 384 shared the left-over
/// players out over groups of 22; this replaces it.)
library;

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'h2h_fakes.dart';

final _november = DateTime.utc(2026, 11);
final _december = DateTime.utc(2026, 12);

/// 2026-10-31 21:30 UTC is 2026-11-01 00:30 in Riyadh: already November.
final _novemberNight = DateTime.utc(2026, 10, 31, 21, 30);

/// 2026-11-30 22:00 UTC is 2026-12-01 01:00 in Riyadh.
final _decemberNight = DateTime.utc(2026, 11, 30, 22);

/// A store holding a judged November, and a source whose November order is
/// players 1 .. [count].
({FakeH2hLeagueStore store, FakeH2hDrawSource source}) _judgedNovember(
  int count,
) {
  final store = FakeH2hLeagueStore()
    ..months[_november] = H2hMonthInfo(
      monthStart: _november,
      isPilot: false,
      seatedCount: 45,
    )
    ..closed[_november] = 45;
  final source = FakeH2hDrawSource()
    ..active[_november] = [for (var i = 1; i <= count; i++) userNo(i)];
  return (store: store, source: source);
}

Future<List<H2hDrawGroup>> _drawDecember(
  int count, {
  bool waitingGroups = true,
}) async {
  final world = _judgedNovember(count);
  final result = await DrawH2hMonth(
    leagues: world.store,
    source: world.source,
    idGenerator: SequenceIds(),
    waitingGroups: waitingGroups,
  ).call(now: _decemberNight);
  expect((result as Ok<int>).value, count);
  return [for (final g in world.store.drawn[_december]!) g.group];
}

/// (division, group index, players, seats, waiting) of every group drawn.
List<(H2hDivision, int, int, int, bool)> _shape(List<H2hDrawGroup> groups) => [
  for (final g in groups)
    (g.division, g.groupIndex, g.seats.length, g.capacity, g.waiting),
];

void main() {
  group('the December draw deals everyone after the 160 like a snake', () {
    test(
      '248 players: eight groups of 20, then four of 20 and a last of 8',
      () async {
        final groups = await _drawDecember(248);

        expect(_shape(groups), [
          for (var i = 0; i < 8; i++) (H2hDivision.first, i, 20, 20, false),
          for (var i = 0; i < 4; i++) (H2hDivision.second, i, 20, 20, false),
          (H2hDivision.second, 4, 8, 20, false),
        ]);
        // What a player sees: groups 1 to 8, then 9 to 13.
        expect(
          [
            for (final g in groups)
              H2hLeaguePolicy.groupNumberOf(
                division: g.division,
                groupIndex: g.groupIndex,
                eliteGroupCount: H2hLeaguePolicy.fairGroups,
              ),
          ],
          [for (var n = 1; n <= 13; n++) n],
        );
        // Everyone is seated once.
        final seated = <UserId>{
          for (final g in groups)
            for (final s in g.seats) s.userId,
        };
        expect(seated, hasLength(248));
      },
    );

    test('the 160 are the first 160 of the order; the 88 after them are '
        'dealt as a snake over groups 9 to 13', () async {
      final groups = await _drawDecember(248);

      final elite = {
        for (final g in groups)
          if (g.division == H2hDivision.first)
            for (final s in g.seats) s.userId,
      };
      expect(elite, {for (var i = 1; i <= 160; i++) userNo(i)});

      // Five groups: 161..165 go to groups 9..13, 166..170 back from 13 to
      // 9, and so on, so group 9 holds the 161st, 170th, 171st and 180th.
      expect(
        [for (final s in groups[8].seats.take(4)) s.userId],
        [userNo(161), userNo(170), userNo(171), userNo(180)],
      );
      expect(
        [for (final s in groups[9].seats.take(4)) s.userId],
        [userNo(162), userNo(169), userNo(172), userNo(179)],
      );
      // The last group is full after eight passes and is skipped from then.
      expect(
        [for (final s in groups[12].seats) s.userId],
        [
          for (final n in [165, 166, 175, 176, 185, 186, 195, 196]) userNo(n),
        ],
      );
      expect(
        [for (final s in groups[8].seats) s.slot],
        [for (var i = 0; i < 20; i++) i],
      );
      expect(
        [for (final s in groups[12].seats) s.slot],
        [for (var i = 0; i < 8; i++) i],
      );
    });

    test('only the eight elite groups reach the cup: groups 9 and on have no '
        'cup places', () {
      expect(H2hLeaguePolicy.cupZoneOf(H2hDivision.second, 20), 0);
      expect(
        H2hLeaguePolicy.cupZoneOf(H2hDivision.first, 20, qualifiers: 2),
        2,
      );
    });

    test(
      '243 players: the 83 left make four groups of 20 and one of 3',
      () async {
        final groups = await _drawDecember(243);

        expect(_shape(groups).skip(8).toList(), [
          for (var i = 0; i < 4; i++) (H2hDivision.second, i, 20, 20, false),
          (H2hDivision.second, 4, 3, 20, false),
        ]);
      },
    );

    test('exactly 160: eight groups and no extra group', () async {
      final groups = await _drawDecember(160);

      expect(_shape(groups), [
        for (var i = 0; i < 8; i++) (H2hDivision.first, i, 20, 20, false),
      ]);
    });

    test('180 players: the 20 left are one extra group of twenty', () async {
      final groups = await _drawDecember(180);

      expect(_shape(groups).skip(8).toList(), [
        (H2hDivision.second, 0, 20, 20, false),
      ]);
    });

    test(
      '250 players: the last group has the 10 left and plays at once',
      () async {
        final groups = await _drawDecember(250);

        expect(_shape(groups).skip(8).toList(), [
          for (var i = 0; i < 4; i++) (H2hDivision.second, i, 20, 20, false),
          (H2hDivision.second, 4, 10, 20, false),
        ]);
      },
    );

    test(
      'fewer than twenty left (170: 10 left) is one group that plays',
      () async {
        final groups = await _drawDecember(170);

        expect(_shape(groups).skip(8).toList(), [
          (H2hDivision.second, 0, 10, 20, false),
        ]);
      },
    );

    test('a single player left over joins the group before him: 181 players '
        'make one extra group of 21 in 22 seats', () async {
      final groups = await _drawDecember(181);

      expect(_shape(groups).skip(8).toList(), [
        (H2hDivision.second, 0, 21, 22, false),
      ]);
    });

    test(
      'with new players off (no waiting groups) the draw is the same',
      () async {
        final on = await _drawDecember(250);
        final off = await _drawDecember(250, waitingGroups: false);

        expect(_shape(off), _shape(on));
      },
    );
  });

  group('November keeps its own draw', () {
    test('248 players in November 2026: four elite groups and extra groups '
        'of twenty, none of 22 seats', () async {
      final store = FakeH2hLeagueStore();
      final source = FakeH2hDrawSource()
        ..active[DateTime.utc(2026, 10)] = [
          for (var i = 1; i <= 248; i++) userNo(i),
        ];

      final result = await DrawH2hMonth(
        leagues: store,
        source: source,
        idGenerator: SequenceIds(),
      ).call(now: _novemberNight);

      expect((result as Ok<int>).value, 248);
      final groups = [for (final g in store.drawn[_november]!) g.group];
      expect(
        groups.where((g) => g.division == H2hDivision.first),
        hasLength(4),
      );
      expect(groups.every((g) => g.capacity == 20), isTrue);
      expect(groups.where((g) => g.seats.length > 20), isEmpty);
    });
  });
}
