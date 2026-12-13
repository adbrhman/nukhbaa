import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

T _ok<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => fail('unexpected error: ${error.code}'),
};

String _code<T>(Result<T> result) => switch (result) {
  Ok<T>() => fail('expected an error'),
  Err<T>(:final error) => error.code,
};

const _a = FriendDuelTeamId('a');
const _b = FriendDuelTeamId('b');
const _c = FriendDuelTeamId('c');
const _d = FriendDuelTeamId('d');

FriendDuelTeam _team(FriendDuelTeamId id, int? slot, {int age = 0}) =>
    FriendDuelTeam.fromStored(
      id: id,
      duelId: const FriendDuelId('duel'),
      leaderId: UserId('${id.value}1'),
      name: id.value,
      slot: slot,
      createdAt: DateTime.utc(2026, 12, 13, age),
    );

/// Two players a team: `a1`, `a2`, ...
final Map<UserId, FriendDuelTeamId> _rosters = {
  for (final id in [_a, _b, _c, _d])
    for (var i = 1; i <= 2; i++) UserId('${id.value}$i'): id,
};

H2hRoundScore _score(String player, int round, int points, {int exact = 0}) =>
    H2hRoundScore(
      userId: UserId(player),
      round: round,
      points: points,
      exactCount: exact,
      predictedCount: 1,
    );

List<FriendDuelTeamStanding> _table(
  List<FriendDuelTeam> teams,
  List<H2hRoundScore> scores, {
  Set<int> settled = const {1},
}) => _ok(
  FriendDuelTeamScoring.table(
    teams: teams,
    rosters: _rosters,
    settledRounds: settled,
    scores: scores,
  ),
);

FriendDuelTeamFinalist _finalist(
  FriendDuelTeamId id, {
  int points = 10,
  int correct = 5,
  int total = 50,
}) => FriendDuelTeamFinalist(
  teamId: id,
  finalPoints: points,
  roomCorrect: correct,
  tablePoints: total,
);

void main() {
  group('round', () {
    test('adds up the players of each team', () {
      final totals = FriendDuelTeamScoring.roundScores(
        rosters: _rosters,
        scores: [
          _score('a1', 1, 20, exact: 1),
          _score('a2', 1, 13, exact: 2),
          _score('b1', 1, 30),
          _score('a1', 2, 4),
          _score('stranger', 1, 99),
        ],
      );
      expect(
        {for (final t in totals) '${t.teamId.value}${t.round}': t.points},
        {'a1': 33, 'b1': 30, 'a2': 4},
      );
      expect(totals.first.exactCount, 3);
    });

    test('the higher total wins', () {
      final table = _table(
        [_team(_a, 0), _team(_b, 1)],
        [_score('a1', 1, 20), _score('a2', 1, 13), _score('b1', 1, 30)],
      );
      expect(table.map((s) => s.teamId), [_a, _b]);
      expect(table.map((s) => s.leaguePoints), [3, 0]);
      expect(table.first.matches.single.points, 33);
      expect(table.first.matches.single.opponentPoints, 30);
      expect(table.last.matches.single.result, H2hMatchResult.loss);
    });

    test('equal totals draw, even with no prediction at all', () {
      final table = _table([_team(_a, 0), _team(_b, 1)], const []);
      expect(table.map((s) => s.drawn), [1, 1]);
    });

    test('an unsettled round and the final do not count', () {
      final table = _table(
        [_team(_a, 0), _team(_b, 1)],
        [_score('a1', 1, 9), _score('b1', 2, 9)],
        settled: const {2},
      );
      expect(table.map((s) => s.matches), [isEmpty, isEmpty]);
      expect(table.map((s) => s.pointsFor), [0, 0]);
    });
  });

  group('table', () {
    // Rounds of four seats in order: a-d b-c, a-b c-d, a-c b-d.
    test('level teams are split by their meeting', () {
      final table = _table(
        [
          _team(_a, 0, age: 2),
          _team(_b, 1, age: 1),
          _team(_c, 2),
          _team(_d, 3),
        ],
        [
          _score('a1', 1, 10),
          _score('a1', 2, 10),
          _score('b1', 1, 5),
          _score('b1', 2, 5),
          _score('b1', 3, 10),
          _score('c1', 2, 1),
          _score('c1', 3, 1),
          _score('d1', 2, 1),
        ],
        settled: const {1, 2, 3},
      );
      expect(table.map((s) => s.teamId), [_a, _b, _c, _d]);
      expect(table.map((s) => s.leaguePoints), [6, 6, 4, 1]);
      expect(table.map((s) => s.pointsFor), [20, 20, 2, 1]);
      expect(table.map((s) => s.rank), [1, 2, 3, 4]);
    });

    test('teams level on everything go by age', () {
      final table = _table([_team(_a, 0, age: 1), _team(_b, 1)], const []);
      expect(table.map((s) => s.teamId), [_b, _a]);
    });

    test('refuses a team with no seat', () {
      expect(
        _code(
          FriendDuelTeamScoring.table(
            teams: [_team(_a, 0), _team(_b, 1), _team(_c, null)],
            rosters: _rosters,
            settledRounds: const {},
            scores: const [],
          ),
        ),
        'friend_duel.invalid_seats',
      );
    });
  });

  group('final', () {
    test('reads the rules in order', () {
      final cases = [
        (
          _finalist(_b, points: 11, correct: 0, total: 0),
          FriendDuelTeamFinalOutcome.points,
          _b,
        ),
        (
          _finalist(_b, correct: 6, total: 0),
          FriendDuelTeamFinalOutcome.correct,
          _b,
        ),
        (_finalist(_b, total: 51), FriendDuelTeamFinalOutcome.total, _b),
        (_finalist(_b), FriendDuelTeamFinalOutcome.table, _a),
      ];
      for (final (second, outcome, winner) in cases) {
        final decision = _ok(
          FriendDuelTeamScoring.decideFinal(
            first: _finalist(_a),
            second: second,
          ),
        );
        expect(decision.outcome, outcome);
        expect(decision.winner, winner);
      }
    });

    test('refuses one team twice', () {
      expect(
        _code(
          FriendDuelTeamScoring.decideFinal(
            first: _finalist(_a),
            second: _finalist(_a),
          ),
        ),
        'friend_duel.final_same_team',
      );
    });

    test('adds up the figures of a team', () {
      FriendDuelFinalist figure(String player, int points, int correct) =>
          FriendDuelFinalist(
            userId: UserId(player),
            finalPoints: points,
            finalPredicted: 1,
            roomCorrect: correct,
            monthlyRank: null,
          );
      final standing = _table(
        [_team(_a, 0), _team(_b, 1)],
        [_score('a1', 1, 7)],
      ).first;
      final finalist = FriendDuelTeamScoring.finalistOf(
        standing: standing,
        rosters: _rosters,
        figures: [figure('a1', 3, 4), figure('a2', 5, 1), figure('b1', 9, 9)],
      );
      expect(finalist.finalPoints, 8);
      expect(finalist.roomCorrect, 5);
      expect(finalist.tablePoints, 7);
    });
  });
}
