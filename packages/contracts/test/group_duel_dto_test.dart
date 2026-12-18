import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

void main() {
  group('GroupDuelDayPairDto', () {
    test('round-trips a duel with both names', () {
      const dto = GroupDuelDayPairDto(
        first: 'u-1',
        firstName: 'Me',
        firstPoints: 9,
        second: 'u-2',
        secondName: 'Friend',
        secondPoints: 4,
        result: GroupDuelDayPairDto.resultFirstWins,
      );

      final back = GroupDuelDayPairDto.fromJson(dto.toJson());

      expect(back.first, 'u-1');
      expect(back.firstName, 'Me');
      expect(back.firstPoints, 9);
      expect(back.second, 'u-2');
      expect(back.secondName, 'Friend');
      expect(back.secondPoints, 4);
      expect(back.result, GroupDuelDayPairDto.resultFirstWins);
    });

    test('a member without a name is absent on the wire', () {
      const dto = GroupDuelDayPairDto(
        first: 'u-1',
        firstPoints: 5,
        second: 'u-2',
        secondPoints: 5,
        result: GroupDuelDayPairDto.resultDraw,
      );

      final Map<String, Object?> json = dto.toJson();

      expect(json.containsKey('first_name'), isFalse);
      expect(json.containsKey('second_name'), isFalse);
      expect(
        GroupDuelDayPairDto.fromJson(json).result,
        GroupDuelDayPairDto.resultDraw,
      );
    });

    test('reads a body with missing keys without throwing', () {
      final dto = GroupDuelDayPairDto.fromJson(const <String, Object?>{});

      expect(dto.first, '');
      expect(dto.firstPoints, 0);
      expect(dto.result, GroupDuelDayPairDto.resultDraw);
    });

    test('the result tokens are the ones the database stores', () {
      expect(GroupDuelDayPairDto.resultFirstWins, 'first_wins');
      expect(GroupDuelDayPairDto.resultSecondWins, 'second_wins');
      expect(GroupDuelDayPairDto.resultDraw, 'draw');
    });
  });

  group('GroupDuelDayDto', () {
    test('round-trips a settled day', () {
      const dto = GroupDuelDayDto(
        cycleNo: 2,
        rosterSize: 4,
        day: '2026-12-10',
        status: GroupDuelDayDto.statusSettled,
        dayNo: 3,
        resting: 'u-3',
        restingName: 'Third',
        duels: <GroupDuelDayPairDto>[
          GroupDuelDayPairDto(
            first: 'u-1',
            firstPoints: 9,
            second: 'u-2',
            secondPoints: 4,
            result: GroupDuelDayPairDto.resultFirstWins,
          ),
        ],
      );

      final back = GroupDuelDayDto.fromJson(dto.toJson());

      expect(back.cycleNo, 2);
      expect(back.rosterSize, 4);
      expect(back.day, '2026-12-10');
      expect(back.status, GroupDuelDayDto.statusSettled);
      expect(back.dayNo, 3);
      expect(back.resting, 'u-3');
      expect(back.restingName, 'Third');
      expect(back.duels.single.first, 'u-1');
      expect(back.isCancelled, isFalse);
    });

    test('a cancelled day carries no number and no resting member', () {
      const dto = GroupDuelDayDto(
        cycleNo: 2,
        rosterSize: 4,
        day: '2026-12-11',
        status: GroupDuelDayDto.statusCancelled,
        duels: <GroupDuelDayPairDto>[],
      );

      final Map<String, Object?> json = dto.toJson();
      final back = GroupDuelDayDto.fromJson(json);

      expect(back.isCancelled, isTrue);
      expect(json.containsKey('day_no'), isFalse);
      expect(json.containsKey('resting'), isFalse);
      expect(back.duels, isEmpty);
    });

    test('reads a legacy body with missing keys', () {
      final dto = GroupDuelDayDto.fromJson(const <String, Object?>{});

      expect(dto.cycleNo, 0);
      expect(dto.day, '');
      expect(dto.status, GroupDuelDayDto.statusSettled);
      expect(dto.duels, isEmpty);
    });
  });

  group('GroupDuelStandingsDto', () {
    test('round-trips the standings of a cycle', () {
      const dto = GroupDuelStandingsDto(
        cycleNo: 2,
        startsOn: '2026-12-08',
        daysInCycle: 5,
        settledDays: 3,
        isComplete: false,
        rows: <GroupDuelStandingRowDto>[
          GroupDuelStandingRowDto(
            userId: 'u-2',
            name: 'Friend',
            rank: 1,
            played: 3,
            wins: 2,
            draws: 1,
            losses: 0,
            pointsFor: 14,
            leaguePoints: 7,
          ),
          GroupDuelStandingRowDto(
            userId: 'u-9',
            rank: 2,
            played: 0,
            wins: 0,
            draws: 0,
            losses: 0,
            pointsFor: 0,
            leaguePoints: 0,
          ),
        ],
      );

      final back = GroupDuelStandingsDto.fromJson(dto.toJson());

      expect(back.cycleNo, 2);
      expect(back.startsOn, '2026-12-08');
      expect(back.daysInCycle, 5);
      expect(back.settledDays, 3);
      expect(back.isComplete, isFalse);
      expect(back.rows.first.name, 'Friend');
      expect(back.rows.first.leaguePoints, 7);
      // A member who left the group keeps their line but has no name.
      expect(back.rows.last.name, isNull);
      expect(back.rows.last.rank, 2);
    });

    test('round-trips the latest duel of a member, absent when none', () {
      const dto = GroupDuelStandingsDto(
        cycleNo: 2,
        startsOn: '2026-12-08',
        daysInCycle: 3,
        settledDays: 1,
        isComplete: false,
        rows: <GroupDuelStandingRowDto>[
          GroupDuelStandingRowDto(
            userId: 'u-1',
            name: 'Me',
            rank: 2,
            played: 1,
            wins: 0,
            draws: 0,
            losses: 1,
            pointsFor: 3,
            leaguePoints: 0,
            lastDuel: GroupDuelLastDuelDto(
              opponentId: 'u-2',
              opponentName: 'Nasser',
              outcome: GroupDuelLastDuelDto.outcomeLoss,
              ownPoints: 3,
              opponentPoints: 6,
            ),
          ),
          GroupDuelStandingRowDto(
            userId: 'u-3',
            rank: 3,
            played: 0,
            wins: 0,
            draws: 0,
            losses: 0,
            pointsFor: 0,
            leaguePoints: 0,
          ),
        ],
      );

      final json = dto.toJson();
      final rows = (json['rows']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(rows.last.containsKey('last_duel'), isFalse);

      final back = GroupDuelStandingsDto.fromJson(json);
      final last = back.rows.first.lastDuel!;
      expect(last.opponentId, 'u-2');
      expect(last.opponentName, 'Nasser');
      expect(last.outcome, GroupDuelLastDuelDto.outcomeLoss);
      expect(last.ownPoints, 3);
      expect(last.opponentPoints, 6);
      expect(back.rows.last.lastDuel, isNull);
    });

    test('a latest duel without a name or keys reads as a level duel', () {
      final dto = GroupDuelLastDuelDto.fromJson(const <String, Object?>{});

      expect(dto.opponentId, '');
      expect(dto.opponentName, isNull);
      expect(dto.outcome, GroupDuelLastDuelDto.outcomeDraw);
      expect(dto.toJson().containsKey('opponent_name'), isFalse);
    });

    test('reads a legacy body with missing keys', () {
      final dto = GroupDuelStandingsDto.fromJson(const <String, Object?>{});

      expect(dto.cycleNo, 0);
      expect(dto.startsOn, '');
      expect(dto.isComplete, isFalse);
      expect(dto.rows, isEmpty);
    });
  });
}
