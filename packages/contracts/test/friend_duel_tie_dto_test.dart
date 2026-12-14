import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

// NKtlg06
Map<String, Object?> _wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  const one = 'eeeeeeee-0000-0000-0000-000000000001';
  const two = 'eeeeeeee-0000-0000-0000-000000000002';
  const three = 'eeeeeeee-0000-0000-0000-000000000003';

  const ties = FriendDuelTiesDto(
    stageCount: 2,
    ties: [
      FriendDuelTieDto(
        id: 'dddddddd-0000-4000-8000-000000000001',
        stage: 1,
        place: 0,
        firstTeamId: one,
        secondTeamId: two,
        firstTotal: 14,
        secondTotal: 9,
        winnerTeamId: one,
        decidedBy: 'aggregate',
        legs: [
          FriendDuelTieLegDto(
            legNo: 1,
            round: 1,
            hostTeamId: two,
            firstPoints: 8,
            secondPoints: 5,
          ),
          FriendDuelTieLegDto(legNo: 2, round: 2, hostTeamId: one),
        ],
      ),
      FriendDuelTieDto(
        id: 'dddddddd-0000-4000-8000-000000000002',
        stage: 1,
        place: 1,
        firstTeamId: three,
        winnerTeamId: three,
        decidedBy: 'bye',
      ),
    ],
  );

  test('the ties of a room cross the wire unchanged', () {
    expect(FriendDuelTiesDto.fromJson(_wire(ties.toJson())), ties);
  });

  test('a bye has no second team, and an open leg has no points', () {
    final bye = ties.ties.last.toJson();
    expect(bye.containsKey('second_team_id'), isFalse);
    expect(bye['legs'], isEmpty);

    final open = ties.ties.first.legs.last.toJson();
    expect(open.containsKey('first_points'), isFalse);
    expect(open.containsKey('second_points'), isFalse);
  });

  test('a payload without ties has none', () {
    final read = FriendDuelTiesDto.fromJson(const {'stage_count': 3});

    expect(read.ties, isEmpty);
    expect(read.stageCount, 3);
    expect(read.schemaVersion, 1);
  });

  test('the balance crosses the wire unchanged', () {
    const balance = FriendDuelBalanceDto(
      percent: 72,
      unbalanced: true,
      weakestTeamId: two,
      strongestTeamId: one,
    );

    expect(FriendDuelBalanceDto.fromJson(_wire(balance.toJson())), balance);
  });
}
