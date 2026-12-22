// NK441: why a cup pair was decided, through the board's real JSON.
import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

const H2hCupPlayerDto _home = H2hCupPlayerDto(
  userId: 'u-1',
  displayName: 'Home',
  groupNumber: 7,
  isMe: false,
);

const H2hCupPlayerDto _away = H2hCupPlayerDto(
  userId: 'u-2',
  displayName: 'Away',
  groupNumber: 3,
  isMe: true,
);

/// [pair] on a board, sent through JSON text and read back as the app does.
(Map<String, Object?>, H2hCupBoardPairDto) _wire(H2hCupBoardPairDto pair) {
  final board = H2hCupBoardDto(
    monthStart: '2026-12-01',
    paths: [
      H2hCupBoardPathDto(
        place: 1,
        stages: [
          H2hCupBoardStageDto(
            round: 'quarter',
            cupDay: 2,
            phase: 'decided',
            attempt: 1,
            day: '2026-12-21',
            pairs: [pair],
          ),
        ],
      ),
    ],
  );
  final json = (jsonDecode(jsonEncode(board.toJson())) as Map<Object?, Object?>)
      .cast<String, Object?>();
  final paths = json['paths']! as List<Object?>;
  final stages = (paths.single! as Map<String, Object?>)['stages'];
  final stage = (stages! as List<Object?>).single! as Map<String, Object?>;
  final sent =
      (stage['pairs']! as List<Object?>).single! as Map<String, Object?>;
  final read = H2hCupBoardDto.fromJson(json);
  return (sent, read.paths.single.stages.single.pairs.single);
}

void main() {
  test('a decided pair keeps its reason, its zeros and both months', () {
    final (_, back) = _wire(
      const H2hCupBoardPairDto(
        slot: 1,
        home: _home,
        away: _away,
        decided: true,
        winnerUserId: 'u-1',
        homePoints: 0,
        awayPoints: 0,
        outcome: 'league',
        homeExact: 0,
        awayExact: 0,
        homeMonth: H2hCupMonthDto(points: 102, exact: 33, leaguePoints: 36),
        awayMonth: H2hCupMonthDto(points: 102, exact: 32, leaguePoints: 41),
        fixtures: [],
      ),
    );

    expect(back.outcome, 'league');
    expect(back.homeExact, 0);
    expect(back.awayExact, 0);
    expect(back.homeMonth?.points, 102);
    expect(back.homeMonth?.exact, 33);
    expect(back.homeMonth?.leaguePoints, 36);
    expect(back.awayMonth?.points, 102);
    expect(back.awayMonth?.exact, 32);
    expect(back.awayMonth?.leaguePoints, 41);
  });

  test('a pair without them sends no key and reads as null', () {
    final (sent, back) = _wire(
      const H2hCupBoardPairDto(
        slot: 1,
        home: _home,
        away: _away,
        decided: false,
        fixtures: [],
      ),
    );

    for (final key in [
      'outcome',
      'home_exact',
      'away_exact',
      'home_month',
      'away_month',
    ]) {
      expect(sent.containsKey(key), isFalse, reason: key);
    }
    expect(back.outcome, isNull);
    expect(back.homeExact, isNull);
    expect(back.awayExact, isNull);
    expect(back.homeMonth, isNull);
    expect(back.awayMonth, isNull);
  });
}
