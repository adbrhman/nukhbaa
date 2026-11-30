/// Script 384 (NK384_01, owner 2026-11-30): the December 2026 draw through
/// the real `DrawH2hMonth`. The first 160 players fill the eight elite
/// groups of twenty (group 1 to 8, the only ones that reach the Elite Cup);
/// every player after them goes into the extra groups from group 9, twenty
/// at a time, in the same order. When what the groups of twenty leave over fits
/// two more seats to a group, it is shared out over them (88 left: four
/// groups of 22); otherwise the last group waits for its twentieth player.
/// November keeps its own draw.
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
  group('the December draw shares everyone after the 160', () {
    test(
      '248 players: eight groups of 20, then groups 9 to 12 of 22',
      () async {
        final groups = await _drawDecember(248);

        expect(_shape(groups), [
          for (var i = 0; i < 8; i++) (H2hDivision.first, i, 20, 20, false),
          for (var i = 0; i < 4; i++) (H2hDivision.second, i, 22, 22, false),
        ]);
        // What a player sees: groups 1 to 8, then 9 to 12.
        expect(
          [
            for (final g in groups)
              H2hLeaguePolicy.groupNumberOf(
                division: g.division,
                groupIndex: g.groupIndex,
                eliteGroupCount: H2hLeaguePolicy.fairGroups,
              ),
          ],
          [for (var n = 1; n <= 12; n++) n],
        );
        // Everyone is seated once.
        final seated = <UserId>{
          for (final g in groups)
            for (final s in g.seats) s.userId,
        };
        expect(seated, hasLength(248));
      },
    );

    test('the 160 are the first 160 of the order; the 88 follow in order, '
        'and every slot of a 22-seat group is distinct', () async {
      final groups = await _drawDecember(248);

      final elite = {
        for (final g in groups)
          if (g.division == H2hDivision.first)
            for (final s in g.seats) s.userId,
      };
      expect(elite, {for (var i = 1; i <= 160; i++) userNo(i)});

      final firstExtra = groups[8];
      expect(
        [for (final s in firstExtra.seats) s.userId],
        [for (var i = 161; i <= 182; i++) userNo(i)],
      );
      expect(
        [for (final s in firstExtra.seats) s.slot],
        [for (var i = 0; i < 22; i++) i],
      );
      expect(
        [for (final s in groups[11].seats) s.userId],
        [for (var i = 227; i <= 248; i++) userNo(i)],
      );
    });

    test('only the eight elite groups reach the cup: groups 9 and on have no '
        'cup places', () {
      expect(H2hLeaguePolicy.cupZoneOf(H2hDivision.second, 22), 0);
      expect(
        H2hLeaguePolicy.cupZoneOf(H2hDivision.first, 20, qualifiers: 2),
        2,
      );
    });

    test('243 players: the 83 left make groups of 21, 21, 21 and 20', () async {
      final groups = await _drawDecember(243);

      expect(_shape(groups).skip(8).toList(), [
        (H2hDivision.second, 0, 21, 22, false),
        (H2hDivision.second, 1, 21, 22, false),
        (H2hDivision.second, 2, 21, 22, false),
        (H2hDivision.second, 3, 20, 20, false),
      ]);
    });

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

    test('too many left over to share (250: 90 left) keeps groups of twenty '
        'and a last waiting group', () async {
      final groups = await _drawDecember(250);

      expect(_shape(groups).skip(8).toList(), [
        (H2hDivision.second, 0, 20, 20, false),
        (H2hDivision.second, 1, 20, 20, false),
        (H2hDivision.second, 2, 20, 20, false),
        (H2hDivision.second, 3, 20, 20, false),
        (H2hDivision.second, 4, 10, 20, true),
      ]);
    });

    test(
      'fewer than twenty left (170: 10 left) is one waiting group',
      () async {
        final groups = await _drawDecember(170);

        expect(_shape(groups).skip(8).toList(), [
          (H2hDivision.second, 0, 10, 20, true),
        ]);
      },
    );

    test('with new players off (no waiting groups) the 88 are still shared '
        'out over groups of 22', () async {
      final groups = await _drawDecember(248, waitingGroups: false);

      expect(_shape(groups).skip(8).toList(), [
        for (var i = 0; i < 4; i++) (H2hDivision.second, i, 22, 22, false),
      ]);
    });

    test('with new players off, what cannot be shared out plays as a group '
        'of its own and does not wait', () async {
      final groups = await _drawDecember(250, waitingGroups: false);

      expect(_shape(groups).last, (H2hDivision.second, 4, 10, 20, false));
    });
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
