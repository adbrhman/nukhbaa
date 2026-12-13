import 'dart:convert';

import 'package:contracts/contracts.dart';
import 'package:test/test.dart';

Map<String, Object?> _wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  const duel = FriendDuelDto(
    id: '11111111-1111-4111-8111-111111111111',
    groupId: '22222222-2222-4222-8222-222222222222',
    name: 'Room one',
    size: 10,
    status: 'running',
    memberCount: 10,
    creatorId: '33333333-3333-4333-8333-333333333333',
    creatorName: 'Creator',
    createdAt: '2026-12-01T08:00:00.000Z',
    approvedAt: '2026-12-02T08:00:00.000Z',
    isMember: true,
  );

  const members = [
    FriendDuelMemberDto(
      userId: '33333333-3333-4333-8333-333333333333',
      displayName: 'Creator',
      isCreator: true,
      avatarUrl: '/avatars/creator.png',
    ),
    FriendDuelMemberDto(
      userId: '44444444-4444-4444-8444-444444444444',
      displayName: 'Second',
      isCreator: false,
    ),
  ];

  const standings = [
    H2hStandingDto(
      rank: 1,
      userId: '33333333-3333-4333-8333-333333333333',
      displayName: 'Creator',
      played: 3,
      won: 2,
      drawn: 1,
      lost: 0,
      leaguePoints: 7,
      pointsFor: 41,
      exactCount: 2,
      form: ['win', 'draw', 'win'],
      isMe: true,
    ),
  ];

  const rounds = [
    H2hRoundViewDto(
      round: 1,
      day: '2026-12-05',
      status: 'settled',
      fixtureCount: 4,
      opponentUserId: '44444444-4444-4444-8444-444444444444',
      opponentName: 'Second',
      myPoints: 12,
      opponentPoints: 9,
      result: 'win',
    ),
    H2hRoundViewDto(
      round: 2,
      day: '2026-12-06',
      status: 'open',
      fixtureCount: 3,
      opponentHidden: true,
    ),
  ];

  const finalMatch = FriendDuelFinalDto(
    firstUserId: '33333333-3333-4333-8333-333333333333',
    firstName: 'Creator',
    secondUserId: '44444444-4444-4444-8444-444444444444',
    secondName: 'Second',
    winnerUserId: '33333333-3333-4333-8333-333333333333',
    outcome: 'points',
  );

  group('FriendDuelDto', () {
    test('round-trips through JSON', () {
      expect(FriendDuelDto.fromJson(duel.toJson()), duel);
    });

    test('writes the wire names', () {
      final json = duel.toJson();
      expect(json['schema_version'], 1);
      expect(json['group_id'], duel.groupId);
      expect(json['member_count'], 10);
      expect(json['creator_id'], duel.creatorId);
      expect(json['creator_name'], 'Creator');
      expect(json['created_at'], '2026-12-01T08:00:00.000Z');
      expect(json['approved_at'], '2026-12-02T08:00:00.000Z');
      expect(json['is_member'], isTrue);
      expect(json['suspended'], isFalse);
    });

    test('leaves out the champion and the approval while they are null', () {
      const gathering = FriendDuelDto(
        id: '11111111-1111-4111-8111-111111111111',
        groupId: '22222222-2222-4222-8222-222222222222',
        name: 'Room two',
        size: 12,
        status: 'gathering',
        memberCount: 3,
        creatorId: '33333333-3333-4333-8333-333333333333',
        creatorName: '',
        createdAt: '2026-12-01T08:00:00.000Z',
      );
      final json = gathering.toJson();
      expect(json.containsKey('approved_at'), isFalse);
      expect(json.containsKey('champion_user_id'), isFalse);
      expect(json.containsKey('champion_name'), isFalse);
      expect(FriendDuelDto.fromJson(json), gathering);
    });

    test('carries a champion and a suspension', () {
      const done = FriendDuelDto(
        id: '11111111-1111-4111-8111-111111111111',
        groupId: '22222222-2222-4222-8222-222222222222',
        name: 'Room three',
        size: 20,
        status: 'finished',
        memberCount: 20,
        creatorId: '33333333-3333-4333-8333-333333333333',
        creatorName: 'Creator',
        createdAt: '2026-12-01T08:00:00.000Z',
        approvedAt: '2026-12-02T08:00:00.000Z',
        suspended: true,
        championUserId: '44444444-4444-4444-8444-444444444444',
        championName: 'Second',
      );
      final back = FriendDuelDto.fromJson(_wire(done.toJson()));
      expect(back, done);
      expect(back.suspended, isTrue);
      expect(back.championName, 'Second');
    });

    test('reads a legacy payload without a schema version', () {
      final json = duel.toJson()..remove('schema_version');
      expect(FriendDuelDto.fromJson(json).schemaVersion, 1);
    });

    test('equality tells two rooms apart', () {
      final other = FriendDuelDto.fromJson(duel.toJson()..['status'] = 'final');
      expect(other, isNot(duel));
      expect(other.hashCode, isNot(duel.hashCode));
    });
  });

  group('FriendDuelMemberDto', () {
    test('round-trips with and without a picture', () {
      for (final m in members) {
        expect(FriendDuelMemberDto.fromJson(m.toJson()), m);
      }
      expect(members.last.toJson().containsKey('avatar_url'), isFalse);
    });

    test('writes the wire names', () {
      final json = members.first.toJson();
      expect(json['user_id'], members.first.userId);
      expect(json['display_name'], 'Creator');
      expect(json['is_creator'], isTrue);
      expect(json['avatar_url'], '/avatars/creator.png');
    });
  });

  group('FriendDuelFinalDto', () {
    test('round-trips decided and undecided', () {
      expect(FriendDuelFinalDto.fromJson(finalMatch.toJson()), finalMatch);
      const undecided = FriendDuelFinalDto(
        firstUserId: '33333333-3333-4333-8333-333333333333',
        firstName: 'Creator',
        secondUserId: '44444444-4444-4444-8444-444444444444',
        secondName: 'Second',
      );
      final json = undecided.toJson();
      expect(json.containsKey('winner_user_id'), isFalse);
      expect(json.containsKey('outcome'), isFalse);
      expect(FriendDuelFinalDto.fromJson(json), undecided);
    });

    test('writes the wire names', () {
      final json = finalMatch.toJson();
      expect(json['first_user_id'], finalMatch.firstUserId);
      expect(json['second_name'], 'Second');
      expect(json['winner_user_id'], finalMatch.winnerUserId);
      expect(json['outcome'], 'points');
    });
  });

  group('FriendDuelSheetDto', () {
    const sheet = FriendDuelSheetDto(
      duel: duel,
      members: members,
      standings: standings,
      rounds: rounds,
      finalMatch: finalMatch,
    );

    test('round-trips through the wire, nested shapes included', () {
      final back = FriendDuelSheetDto.fromJson(_wire(sheet.toJson()));
      expect(back, sheet);
      expect(back.standings.single.leaguePoints, 7);
      expect(back.rounds.first.opponentPoints, 9);
      expect(back.rounds.last.opponentHidden, isTrue);
      expect(back.finalMatch?.outcome, 'points');
    });

    test('sends the final under the key final', () {
      final json = sheet.toJson();
      expect(json.containsKey('final'), isTrue);
      expect(json.containsKey('final_match'), isFalse);
    });

    test('is empty before the owner approves the room', () {
      const waiting = FriendDuelSheetDto(duel: duel, members: members);
      final json = waiting.toJson();
      expect(json['standings'], isEmpty);
      expect(json['rounds'], isEmpty);
      expect(json.containsKey('final'), isFalse);
      final back = FriendDuelSheetDto.fromJson(_wire(json));
      expect(back, waiting);
      expect(back.finalMatch, isNull);
    });

    test('tolerates missing lists', () {
      final json = <String, Object?>{'duel': duel.toJson()};
      final back = FriendDuelSheetDto.fromJson(json);
      expect(back.members, isEmpty);
      expect(back.standings, isEmpty);
      expect(back.rounds, isEmpty);
    });

    test('equality sees a change inside the shared league shapes', () {
      final json = _wire(sheet.toJson());
      final standing =
          ((json['standings']! as List<Object?>).first! as Map<String, Object?>)
            ..['league_points'] = 9;
      expect(standing['league_points'], 9);
      expect(FriendDuelSheetDto.fromJson(json), isNot(sheet));

      final roundsJson = _wire(sheet.toJson());
      ((roundsJson['rounds']! as List<Object?>).first!
              as Map<String, Object?>)['my_points'] =
          99;
      expect(FriendDuelSheetDto.fromJson(roundsJson), isNot(sheet));
    });

    test('equality sees a change in the players', () {
      const fewer = FriendDuelSheetDto(
        duel: duel,
        members: [
          FriendDuelMemberDto(
            userId: '33333333-3333-4333-8333-333333333333',
            displayName: 'Creator',
            isCreator: true,
            avatarUrl: '/avatars/creator.png',
          ),
        ],
        standings: standings,
        rounds: rounds,
        finalMatch: finalMatch,
      );
      expect(fewer, isNot(sheet));
    });
  });

  group('CreateFriendDuelRequestDto', () {
    const request = CreateFriendDuelRequestDto(name: 'Room one', size: 14);

    test('round-trips and writes the wire names', () {
      expect(CreateFriendDuelRequestDto.fromJson(request.toJson()), request);
      final json = request.toJson();
      expect(json['schema_version'], 1);
      expect(json['name'], 'Room one');
      expect(json['size'], 14);
    });

    test('equality tells two requests apart', () {
      const other = CreateFriendDuelRequestDto(name: 'Room one', size: 16);
      expect(other, isNot(request));
    });
  });

  group('FriendDuelListDto', () {
    const second = FriendDuelDto(
      id: '55555555-5555-4555-8555-555555555555',
      groupId: '22222222-2222-4222-8222-222222222222',
      name: 'Room two',
      size: 12,
      status: 'gathering',
      memberCount: 3,
      creatorId: '44444444-4444-4444-8444-444444444444',
      creatorName: 'Second',
      createdAt: '2026-12-03T08:00:00.000Z',
      isMember: false,
    );
    const list = FriendDuelListDto(duels: [duel, second]);

    test('round-trips through the wire and keeps the order', () {
      final back = FriendDuelListDto.fromJson(_wire(list.toJson()));
      expect(back, list);
      expect(back.duels.map((d) => d.name), ['Room one', 'Room two']);
      expect(list.toJson()['schema_version'], 1);
    });

    test('an empty list is a list, and a missing key reads as empty', () {
      const empty = FriendDuelListDto(duels: []);
      final wire = _wire(empty.toJson());
      expect(wire['duels'], isEmpty);
      expect(FriendDuelListDto.fromJson(wire).duels, isEmpty);
      expect(FriendDuelListDto.fromJson(const {}).duels, isEmpty);
    });

    test('equality tells the order and the contents apart', () {
      expect(const FriendDuelListDto(duels: [second, duel]), isNot(list));
      expect(const FriendDuelListDto(duels: [duel]), isNot(list));
      expect(const FriendDuelListDto(duels: [duel, second]), list);
    });
  });

  group('OwnerFriendDuelDto', () {
    test('round-trips a standing and a deleted room', () {
      const standing = OwnerFriendDuelDto(duel: duel, groupName: 'Group');
      expect(OwnerFriendDuelDto.fromJson(standing.toJson()), standing);
      expect(standing.toJson().containsKey('deleted_at'), isFalse);

      const deleted = OwnerFriendDuelDto(
        duel: duel,
        groupName: 'Group',
        deletedAt: '2026-12-09T08:00:00.000Z',
      );
      final back = OwnerFriendDuelDto.fromJson(_wire(deleted.toJson()));
      expect(back, deleted);
      expect(back.deletedAt, '2026-12-09T08:00:00.000Z');
      expect(back.toJson()['group_name'], 'Group');
    });
  });

  group('OwnerFriendDuelListDto', () {
    const standing = OwnerFriendDuelDto(duel: duel, groupName: 'Group');
    const deleted = OwnerFriendDuelDto(
      duel: duel,
      groupName: 'Other group',
      deletedAt: '2026-12-09T08:00:00.000Z',
    );
    const list = OwnerFriendDuelListDto(duels: [standing, deleted]);

    test('round-trips through the wire and keeps the order and the flags', () {
      final back = OwnerFriendDuelListDto.fromJson(_wire(list.toJson()));
      expect(back, list);
      expect(back.duels.map((d) => d.groupName), ['Group', 'Other group']);
      expect(back.duels.first.deletedAt, isNull);
      expect(back.duels.last.deletedAt, '2026-12-09T08:00:00.000Z');
      expect(list.toJson()['schema_version'], 1);
    });

    test('an empty list is a list, and a missing key reads as empty', () {
      const empty = OwnerFriendDuelListDto(duels: []);
      final wire = _wire(empty.toJson());
      expect(wire['duels'], isEmpty);
      expect(OwnerFriendDuelListDto.fromJson(wire).duels, isEmpty);
      expect(OwnerFriendDuelListDto.fromJson(const {}).duels, isEmpty);
    });

    test('equality tells the order and the contents apart', () {
      expect(
        const OwnerFriendDuelListDto(duels: [deleted, standing]),
        isNot(list),
      );
      expect(const OwnerFriendDuelListDto(duels: [standing]), isNot(list));
      expect(const OwnerFriendDuelListDto(duels: [standing, deleted]), list);
    });
  });

  // NKtmd04
  group('team mode', () {
    const teamRoom = FriendDuelDto(
      id: '77777777-7777-4777-8777-777777777777',
      groupId: '22222222-2222-4222-8222-222222222222',
      name: 'Cup',
      size: 12,
      status: 'finished',
      memberCount: 12,
      creatorId: '33333333-3333-4333-8333-333333333333',
      creatorName: 'Creator',
      createdAt: '2026-12-01T08:00:00.000Z',
      mode: FriendDuelDto.modeTeams,
      teamSize: 6,
      championTeamId: '88888888-8888-4888-8888-888888888888',
      championTeamName: 'Flame',
    );
    const team = FriendDuelTeamDto(
      id: '88888888-8888-4888-8888-888888888888',
      name: 'Flame',
      leaderId: '33333333-3333-4333-8333-333333333333',
    );
    const player = FriendDuelMemberDto(
      userId: '33333333-3333-4333-8333-333333333333',
      displayName: 'Creator',
      isCreator: true,
      teamId: '88888888-8888-4888-8888-888888888888',
    );
    const sheet = FriendDuelSheetDto(
      duel: teamRoom,
      members: [player],
      teams: [team],
    );

    test('the sheet carries the mode, the teams and each team player', () {
      final back = FriendDuelSheetDto.fromJson(_wire(sheet.toJson()));
      expect(back, sheet);
      expect(back.duel.mode, 'teams');
      expect(back.duel.teamSize, 6);
      expect(back.duel.championTeamName, 'Flame');
      expect(back.teams.single, team);
      expect(back.members.single.teamId, team.id);
      expect(team.toJson()['leader_id'], team.leaderId);
    });

    test('a payload without the new keys is an individual room', () {
      final json = duel.toJson()..remove('mode');
      final back = FriendDuelDto.fromJson(json);
      expect(back.mode, FriendDuelDto.modeIndividual);
      expect(back.teamSize, isNull);
      expect(json.containsKey('team_size'), isFalse);
      expect(members.first.toJson().containsKey('team_id'), isFalse);
      expect(
        FriendDuelSheetDto.fromJson({'duel': duel.toJson()}).teams,
        isEmpty,
      );
    });

    test('a create request names the mode and the team size', () {
      const request = CreateFriendDuelRequestDto(
        name: 'Cup',
        size: 24,
        mode: FriendDuelDto.modeTeams,
        teamSize: 6,
      );
      final wire = _wire(request.toJson());
      expect(wire['mode'], 'teams');
      expect(wire['team_size'], 6);
      expect(CreateFriendDuelRequestDto.fromJson(wire), request);
      final old = CreateFriendDuelRequestDto.fromJson(const {
        'name': 'Room one',
        'size': 10,
      });
      expect(old.mode, FriendDuelDto.modeIndividual);
      expect(old.teamSize, isNull);
    });

    test('equality tells the teams apart', () {
      const other = FriendDuelSheetDto(duel: teamRoom, members: [player]);
      expect(other, isNot(sheet));
    });
  });

  group('FriendDuelRoundDto', () {
    const mine = H2hPickDto(
      homeGoals: 2,
      awayGoals: 1,
      isDouble: true,
      points: 6,
      exact: true,
    );
    const theirs = H2hPickDto(homeGoals: 0, awayGoals: 0, isDouble: false);
    const round = FriendDuelRoundDto(
      round: 3,
      status: 'live',
      opponentUserId: '44444444-4444-4444-8444-444444444444',
      fixtures: [
        H2hRoundFixtureDto(
          fixtureId: '55555555-5555-4555-8555-555555555555',
          homeTeam: 'Home',
          awayTeam: 'Away',
          kickoffAt: '2026-12-12T17:00:00.000Z',
          state: 'finished',
          homeGoals: 2,
          awayGoals: 1,
          mine: mine,
          theirs: theirs,
          theirsHidden: false,
        ),
        H2hRoundFixtureDto(
          fixtureId: '66666666-6666-4666-8666-666666666666',
          homeTeam: 'Home 2',
          awayTeam: 'Away 2',
          kickoffAt: '2026-12-12T20:00:00.000Z',
          state: 'not_started',
          mine: mine,
          theirsHidden: true,
        ),
      ],
    );

    test('a round survives the wire with its picks and states', () {
      final wire = _wire(round.toJson());
      final back = FriendDuelRoundDto.fromJson(wire);
      expect(back, round);
      expect(back.fixtures.map((f) => f.state), ['finished', 'not_started']);
      expect(back.fixtures.first.theirs?.homeGoals, 0);
      expect(back.fixtures.last.theirs, isNull);
      expect(back.fixtures.last.theirsHidden, isTrue);
      expect(wire['schema_version'], 1);
      expect(wire['opponent_user_id'], '44444444-4444-4444-8444-444444444444');
    });

    test('a secret opponent sends no id and no pick of theirs', () {
      const secret = FriendDuelRoundDto(
        round: 4,
        status: 'live',
        opponentHidden: true,
        fixtures: [
          H2hRoundFixtureDto(
            fixtureId: '66666666-6666-4666-8666-666666666666',
            homeTeam: 'Home',
            awayTeam: 'Away',
            state: 'live',
            mine: mine,
            theirsHidden: true,
          ),
        ],
      );
      final wire = _wire(secret.toJson());
      expect(wire['opponent_user_id'], isNull);
      expect(wire['opponent_hidden'], isTrue);
      final back = FriendDuelRoundDto.fromJson(wire);
      expect(back, secret);
      expect(back.opponentUserId, isNull);
      expect(back.fixtures.single.theirs, isNull);
    });

    test('a legacy or empty payload reads with safe defaults', () {
      final empty = FriendDuelRoundDto.fromJson(const {});
      expect(empty.schemaVersion, 1);
      expect(empty.round, 0);
      expect(empty.status, 'upcoming');
      expect(empty.opponentHidden, isFalse);
      expect(empty.opponentUserId, isNull);
      expect(empty.fixtures, isEmpty);
    });

    test('equality tells the fixtures and the fields apart', () {
      const none = FriendDuelRoundDto(round: 3, status: 'live', fixtures: []);
      expect(none, isNot(round));
      expect(
        FriendDuelRoundDto(
          round: 3,
          status: 'settled',
          opponentUserId: round.opponentUserId,
          fixtures: round.fixtures,
        ),
        isNot(round),
      );
      expect(
        FriendDuelRoundDto(
          round: 3,
          status: 'live',
          opponentUserId: round.opponentUserId,
          fixtures: round.fixtures.reversed.toList(),
        ),
        isNot(round),
      );
      expect(
        FriendDuelRoundDto(
          round: 3,
          status: 'live',
          opponentUserId: round.opponentUserId,
          fixtures: [...round.fixtures],
        ),
        round,
      );
    });
  });
}
