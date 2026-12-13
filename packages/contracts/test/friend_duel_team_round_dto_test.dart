import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

// NKtmd09d6c
Map<String, Object?> _wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  const team = 'eeeeeeee-0000-0000-0000-000000000002';
  const rivals = 'eeeeeeee-0000-0000-0000-000000000003';
  const mate = 'aaaaaaaa-0000-0000-0000-000000000008';
  const rival = 'aaaaaaaa-0000-0000-0000-000000000013';

  const mine = H2hPickDto(
    homeGoals: 2,
    awayGoals: 1,
    isDouble: true,
    points: 6,
    exact: true,
  );
  const mateGuess = H2hPickDto(homeGoals: 1, awayGoals: 1, isDouble: false);
  const rivalGuess = H2hPickDto(
    homeGoals: 0,
    awayGoals: 2,
    isDouble: false,
    points: 0,
  );

  const round = FriendDuelTeamRoundDto(
    round: 2,
    status: 'live',
    teamId: team,
    opponentTeamId: rivals,
    teammateIds: [mate],
    opponentIds: [rival],
    fixtures: [
      FriendDuelTeamRoundFixtureDto(
        fixtureId: '55555555-5555-4555-8555-555555555555',
        homeTeam: 'Home',
        awayTeam: 'Away',
        kickoffAt: '2026-12-12T17:00:00.000Z',
        state: 'finished',
        homeGoals: 2,
        awayGoals: 1,
        mine: mine,
        picks: [
          FriendDuelPlayerPickDto(userId: mate, pick: mateGuess),
          FriendDuelPlayerPickDto(userId: rival, pick: rivalGuess),
        ],
        picksHidden: false,
      ),
      FriendDuelTeamRoundFixtureDto(
        fixtureId: '66666666-6666-4666-8666-666666666666',
        homeTeam: 'Home 2',
        awayTeam: 'Away 2',
        kickoffAt: '2026-12-12T20:00:00.000Z',
        state: 'not_started',
        mine: mine,
        picksHidden: true,
      ),
    ],
  );

  group('FriendDuelTeamRoundDto', () {
    test('a round survives the wire with its picks by player', () {
      final wire = _wire(round.toJson());
      final back = FriendDuelTeamRoundDto.fromJson(wire);

      expect(back, round);
      expect(back.hashCode, round.hashCode);
      expect(back.teamId, team);
      expect(back.opponentTeamId, rivals);
      expect(back.teammateIds, [mate]);
      expect(back.opponentIds, [rival]);
      final started = back.fixtures.first;
      expect(started.picks.map((p) => p.userId), [mate, rival]);
      expect(started.picks.first.pick.homeGoals, 1);
      expect(started.picks.last.pick.points, 0);
      expect(started.mine?.exact, isTrue);
      expect(started.picksHidden, isFalse);
      expect(wire['schema_version'], 1);
    });

    test('a fixture not kicked off sends no pick of the others', () {
      final back = FriendDuelTeamRoundDto.fromJson(_wire(round.toJson()));

      final ahead = back.fixtures.last;
      expect(ahead.picks, isEmpty);
      expect(ahead.picksHidden, isTrue);
      expect(ahead.mine, isNotNull);
      expect(ahead.state, 'not_started');
    });

    test('a secret opponent team sends no id and no player of theirs', () {
      const secret = FriendDuelTeamRoundDto(
        round: 1,
        status: 'upcoming',
        teamId: team,
        opponentHidden: true,
        teammateIds: [mate],
        fixtures: <FriendDuelTeamRoundFixtureDto>[],
      );

      final wire = _wire(secret.toJson());

      expect(wire.containsKey('opponent_team_id'), isTrue);
      expect(wire['opponent_team_id'], isNull);
      expect(wire['opponent_hidden'], isTrue);
      expect(wire['opponent_ids'], isEmpty);
      expect(FriendDuelTeamRoundDto.fromJson(wire), secret);
    });

    test('the wire names are the documented ones', () {
      final wire = _wire(round.toJson());

      expect(wire.keys.toSet(), {
        'schema_version',
        'round',
        'status',
        'team_id',
        'opponent_team_id',
        'opponent_hidden',
        'teammate_ids',
        'opponent_ids',
        'fixtures',
      });
      final fixture =
          (wire['fixtures']! as List<Object?>).first! as Map<String, Object?>;
      expect(fixture.containsKey('picks'), isTrue);
      expect(fixture.containsKey('picks_hidden'), isTrue);
      expect(fixture.containsKey('theirs'), isFalse);
      final pick =
          (fixture['picks']! as List<Object?>).first! as Map<String, Object?>;
      expect(pick.keys.toSet(), {'user_id', 'pick'});
    });

    test('a payload with only the team is read with its defaults', () {
      final back = FriendDuelTeamRoundDto.fromJson({'team_id': team});

      expect(back.round, 0);
      expect(back.status, 'upcoming');
      expect(back.teamId, team);
      expect(back.opponentTeamId, isNull);
      expect(back.opponentHidden, isFalse);
      expect(back.teammateIds, isEmpty);
      expect(back.opponentIds, isEmpty);
      expect(back.fixtures, isEmpty);
      expect(back.schemaVersion, 1);
    });

    test('rounds that differ are not equal', () {
      final other = FriendDuelTeamRoundDto.fromJson(
        _wire(round.toJson())..['status'] = 'settled',
      );

      expect(other, isNot(round));
    });
  });
}
