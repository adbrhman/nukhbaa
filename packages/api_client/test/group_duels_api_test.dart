import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:http/http.dart' as http;
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

/// A settled day of the group: the caller beat a friend.
Map<String, Object?> _day() => GroupDuelDayDto(
  cycleNo: 2,
  rosterSize: 4,
  day: '2026-12-10',
  status: GroupDuelDayDto.statusSettled,
  dayNo: 3,
  duels: <GroupDuelDayPairDto>[
    GroupDuelDayPairDto(
      first: 'u-1',
      firstName: 'Me',
      firstPoints: 9,
      second: 'u-2',
      secondName: 'Friend',
      secondPoints: 4,
      result: GroupDuelDayPairDto.resultFirstWins,
    ),
  ],
).toJson();

/// The standings of a cycle: two lines the server counted.
Map<String, Object?> _standings() => GroupDuelStandingsDto(
  cycleNo: 2,
  startsOn: '2026-12-08',
  daysInCycle: 4,
  settledDays: 1,
  isComplete: false,
  rows: <GroupDuelStandingRowDto>[
    GroupDuelStandingRowDto(
      userId: 'u-1',
      name: 'Me',
      rank: 1,
      played: 1,
      wins: 1,
      draws: 0,
      losses: 0,
      pointsFor: 9,
      leaguePoints: 3,
    ),
  ],
).toJson();

void main() {
  group('duelsDay', () {
    test('GET /groups/{id}/duels-day/{day} reads the day', () async {
      final ctx = buildTransport((_) async => okJson(_day()), token: 'jwt');

      final result = await GroupsApi(
        ctx.transport,
      ).duelsDay('g-1', '2026-12-10');

      final GroupDuelDayDto? day = (result as Ok<GroupDuelDayDto?>).value;
      expect(day, isNotNull);
      expect(day!.duels.single.firstName, 'Me');
      expect(day.duels.single.result, 'first_wins');
      final req = ctx.captured.single;
      expect(req.method, 'GET');
      expect(req.url.path, '/groups/g-1/duels-day/2026-12-10');
    });

    test('a day never written is Ok(null)', () async {
      final ctx = buildTransport(
        (_) async => http.Response(
          'null',
          200,
          headers: const {'content-type': 'application/json'},
        ),
        token: 'jwt',
      );

      final result = await GroupsApi(
        ctx.transport,
      ).duelsDay('g-1', '2026-12-09');

      expect((result as Ok<GroupDuelDayDto?>).value, isNull);
    });

    test('a refusal reaches the caller with its code', () async {
      final ctx = buildTransport(
        (_) async => errorEnvelope(400, 'group_duel.day_malformed', 'no'),
        token: 'jwt',
      );

      final result = await GroupsApi(ctx.transport).duelsDay('g-1', 'soon');

      expect(
        (result as Err<GroupDuelDayDto?>).error.code,
        'group_duel.day_malformed',
      );
    });
  });

  group('duelsStandings', () {
    test('GET /groups/{id}/duels-standings reads the newest cycle', () async {
      final ctx = buildTransport((_) async => okJson(_standings()), token: 'j');

      final result = await GroupsApi(ctx.transport).duelsStandings('g-1');

      final GroupDuelStandingsDto? standings =
          (result as Ok<GroupDuelStandingsDto?>).value;
      expect(standings, isNotNull);
      expect(standings!.rows.single.leaguePoints, 3);
      expect(ctx.captured.single.url.path, '/groups/g-1/duels-standings');
      expect(ctx.captured.single.url.queryParameters, isEmpty);
    });

    test('?cycle= names the cycle asked for', () async {
      final ctx = buildTransport((_) async => okJson(_standings()), token: 'j');

      await GroupsApi(ctx.transport).duelsStandings('g-1', cycleNo: 2);

      expect(ctx.captured.single.url.queryParameters, <String, String>{
        'cycle': '2',
      });
    });

    test('a cycle that does not exist is Ok(null)', () async {
      final ctx = buildTransport(
        (_) async => http.Response(
          'null',
          200,
          headers: const {'content-type': 'application/json'},
        ),
        token: 'jwt',
      );

      final result = await GroupsApi(
        ctx.transport,
      ).duelsStandings('g-1', cycleNo: 9);

      expect((result as Ok<GroupDuelStandingsDto?>).value, isNull);
    });

    test('a refusal reaches the caller with its code', () async {
      final ctx = buildTransport(
        (_) async => errorEnvelope(401, 'group.not_a_member', 'no'),
        token: 'jwt',
      );

      final result = await GroupsApi(ctx.transport).duelsStandings('g-1');

      expect(
        (result as Err<GroupDuelStandingsDto?>).error.code,
        'group.not_a_member',
      );
    });
  });
}
