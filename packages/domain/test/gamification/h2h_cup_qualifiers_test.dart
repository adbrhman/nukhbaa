// NK362D_01
import 'package:domain/domain.dart';
import 'package:test/test.dart';

void main() {
  group('the places of each elite group that go to the cup', () {
    test('three up to November 2026, two from December 2026', () {
      expect(H2hCupPolicy.qualifiersOf(DateTime.utc(2026, 10)), 3);
      expect(H2hCupPolicy.qualifiersOf(DateTime.utc(2026, 11)), 3);
      expect(H2hCupPolicy.qualifiersOf(DateTime.utc(2026, 12)), 2);
      expect(H2hCupPolicy.qualifiersOf(DateTime.utc(2027, 1)), 2);
    });

    test('the month of the bracket takes exactly its qualifiers', () {
      expect(
        H2hCupPolicy.qualifiersOf(DateTime.utc(2026, 12)),
        H2hCupPolicy.bracketQualifiers,
      );
    });
  });

  group('the cup places an elite group shows', () {
    test('the zone follows the qualifiers it is given', () {
      expect(
        H2hLeaguePolicy.cupZoneOf(H2hDivision.first, 20, qualifiers: 2),
        2,
      );
      expect(H2hLeaguePolicy.cupZoneOf(H2hDivision.first, 1, qualifiers: 2), 1);
      expect(
        H2hLeaguePolicy.cupZoneOf(H2hDivision.second, 20, qualifiers: 2),
        0,
      );
    });

    test('with none given it is three, as before', () {
      expect(H2hLeaguePolicy.cupZoneOf(H2hDivision.first, 20), 3);
      expect(H2hLeaguePolicy.cupZoneOf(H2hDivision.first, 2), 2);
      expect(H2hLeaguePolicy.cupZoneOf(H2hDivision.second, 20), 0);
    });
  });
}
