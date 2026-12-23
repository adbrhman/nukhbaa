// NK451b
import 'package:domain/domain.dart';
import 'package:test/test.dart';

const _a = UserId('11111111-1111-4111-8111-111111111111');
const _b = UserId('22222222-2222-4222-8222-222222222222');

H2hStanding _standing(UserId user, {int won = 0, int bonus = 0}) => H2hStanding(
  userId: user,
  slot: 0,
  joinedAt: DateTime.utc(2027),
  won: won,
  drawn: 0,
  lost: 0,
  pointsFor: 0,
  exactCount: 0,
  presentRounds: 0,
  matches: const <H2hMatch>[],
  bonusPoints: bonus,
);

void main() {
  test('added points are league points and move the player up', () {
    final ordered = H2hLeaguePolicy.order([
      _standing(_b, won: 1),
      _standing(_a, bonus: 4),
    ]);
    expect(ordered.first.standing.userId, _a);
    expect(ordered.first.standing.leaguePoints, 4);
    expect(ordered.first.standing.pointsFor, 0);
  });

  test('the table reads them from the member', () {
    final table = H2hLeaguePolicy.table(
      capacity: 20,
      members: [
        H2hMember(
          userId: _a,
          slot: 0,
          joinedAt: DateTime.utc(2027),
          bonusPoints: 3,
        ),
      ],
      rounds: [H2hRoundRef(number: 1, day: DateTime.utc(2027, 1, 5))],
      scores: const <H2hRoundScore>[],
    );
    final mine = table.single;
    expect(mine.leaguePoints, mine.won * 3 + mine.drawn + 3);
  });

  test('a merged month counts them once', () {
    final merged = H2hLeaguePolicy.mergeStandings(
      parts: [_standing(_a), _standing(_a, bonus: 3)],
      seat: H2hMember(userId: _a, slot: 0, joinedAt: DateTime.utc(2027)),
    );
    expect(merged.leaguePoints, 3);
  });
}
