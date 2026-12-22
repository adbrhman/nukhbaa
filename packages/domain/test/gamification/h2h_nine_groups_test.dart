/// NK440 (owner, 2026-12-22): from January 2027 nine elite groups; the cup
/// stays a bracket of sixteen.
library;

import 'package:domain/domain.dart';
import 'package:test/test.dart';

UserId _user(int n) =>
    UserId('00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}');

H2hCupEntry _entry(int group, int place, {int points = 0}) => H2hCupEntry(
  userId: _user(group * 10 + place),
  place: place,
  groupNumber: group,
  leaguePoints: 0,
  pointsFor: points,
  exactCount: 0,
);

void main() {
  test('December keeps eight, January opens nine', () {
    expect(H2hLeaguePolicy.eliteGroupsOf(DateTime.utc(2026, 12, 31)), 8);
    expect(H2hLeaguePolicy.eliteGroupsOf(DateTime.utc(2027)), 9);
    expect(H2hLeaguePolicy.eliteGroupsOf(DateTime.utc(2028, 3)), 9);
  });

  test('nine firsts and the seven best seconds enter the cup', () {
    final entries = [
      for (var g = 1; g <= 9; g++) ...[_entry(g, 1), _entry(g, 2, points: g)],
    ];

    final kept = H2hCupPolicy.bracketEntries(entries);

    expect(kept, hasLength(16));
    expect(kept.where((e) => e.place == 1), hasLength(9));
    expect(
      {for (final e in kept.where((e) => e.place == 2)) e.groupNumber},
      {3, 4, 5, 6, 7, 8, 9},
    );
  });

  test('eight groups keep their sixteen', () {
    final entries = [
      for (var g = 1; g <= 8; g++) ...[_entry(g, 1), _entry(g, 2)],
    ];

    expect(H2hCupPolicy.bracketEntries(entries), entries);
  });
}
