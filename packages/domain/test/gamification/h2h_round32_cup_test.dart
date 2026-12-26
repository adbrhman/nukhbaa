/// NK446 (owner, 2026-12-23): the Elite Cup of January 2027, a bracket of
/// thirty-two from the groups 1 to 16.
library;

import 'dart:math';

import 'package:domain/domain.dart';
import 'package:test/test.dart';

UserId _user(int n) =>
    UserId('00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}');

H2hCupEntry _entry(int group, int place) => H2hCupEntry(
  userId: _user(group * 10 + place),
  place: place,
  groupNumber: group,
  leaguePoints: 0,
  pointsFor: 0,
  exactCount: 0,
);

void main() {
  final december = DateTime.utc(2026, 12);
  final january = DateTime.utc(2027);
  final february = DateTime.utc(2027, 2);

  test('from January 2027 the bracket is of thirty-two', () {
    expect(H2hCupPolicy.isRound32(december), isFalse);
    expect(H2hCupPolicy.isRound32(january), isTrue);
    expect(H2hCupPolicy.isRound32(february), isTrue);
    expect(H2hCupPolicy.daysOf(january), H2hCupPolicy.round32Days);
    expect(H2hCupPolicy.daysOf(december), H2hCupPolicy.bracketDays);
    expect(H2hCupPolicy.daysOf(february), H2hCupPolicy.round32Days);
    expect(
      [for (final d in H2hCupPolicy.round32Days) d.single.cupDay],
      [1, 2, 3, 4, 5],
    );
    expect(
      [for (final d in H2hCupPolicy.bracketDays) d.single.cupDay],
      [1, 2, 3, 4],
    );
    expect(H2hCupPolicy.roundFor(32), H2hCupRound.round32);
    expect(H2hCupPolicy.roundFor(17), H2hCupRound.round32);
    expect(H2hCupPolicy.roundFor(16), H2hCupRound.round16);
  });

  test('sixteen groups give thirty-two players and sixteen pairs, and no '
      'group meets itself', () {
    final entries = H2hCupPolicy.bracketEntries([
      for (var g = 1; g <= 16; g++) ...[_entry(g, 1), _entry(g, 2)],
    ], size: H2hCupPolicy.bracketSizeOf(january));
    expect(entries, hasLength(32));
    final byUser = {for (final e in entries) e.userId: e};
    for (var seed = 0; seed < 100; seed++) {
      final pairs = H2hCupPolicy.drawBracket(entries, Random(seed));
      expect(pairs, hasLength(16), reason: 'seed $seed');
      for (final p in pairs) {
        expect(
          byUser[p.home]!.groupNumber == byUser[p.away]!.groupNumber,
          isFalse,
          reason: 'seed $seed',
        );
      }
    }
  });

  test('the groups 1 to 16 play for the cup, the 17th does not', () {
    bool cup(DateTime month, H2hDivision division, int index) =>
        H2hCupPolicy.isCupGroup(month, division: division, groupIndex: index);
    expect(cup(january, H2hDivision.first, 8), isTrue);
    expect(cup(january, H2hDivision.second, 6), isTrue);
    expect(cup(january, H2hDivision.second, 7), isFalse);
    expect(cup(december, H2hDivision.second, 0), isFalse);
    expect(cup(february, H2hDivision.second, 0), isTrue);
    expect(cup(february, H2hDivision.second, 7), isFalse);
    expect(
      H2hLeaguePolicy.cupZoneOf(
        H2hDivision.second,
        12,
        qualifiers: 2,
        inCup: true,
      ),
      2,
    );
  });
}
