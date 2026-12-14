import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

// NKfdl22
const FriendDuelDto _duel = FriendDuelDto(
  id: 'd-1',
  groupId: 'g-1',
  name: 'Room A',
  size: 10,
  status: 'gathering',
  memberCount: 1,
  creatorId: 'u-1',
  creatorName: 'Sami',
  createdAt: '2026-12-12T10:00:00.000Z',
  isMember: true,
);

const FriendDuelSheetDto _sheet = FriendDuelSheetDto(
  duel: _duel,
  members: [
    FriendDuelMemberDto(userId: 'u-1', displayName: 'Sami', isCreator: true),
  ],
);

// NKfdl26b4 data
const FriendDuelRoundDto _round = FriendDuelRoundDto(
  round: 3,
  status: 'live',
  opponentUserId: 'u-2',
  fixtures: [
    H2hRoundFixtureDto(
      fixtureId: 'f-1',
      homeTeam: 'Home',
      awayTeam: 'Away',
      kickoffAt: '2026-12-13T17:00:00.000Z',
      state: 'live',
      mine: H2hPickDto(homeGoals: 2, awayGoals: 1, isDouble: true),
      theirs: H2hPickDto(homeGoals: 1, awayGoals: 1, isDouble: false),
      theirsHidden: false,
    ),
    H2hRoundFixtureDto(
      fixtureId: 'f-2',
      homeTeam: 'Home 2',
      awayTeam: 'Away 2',
      kickoffAt: '2026-12-13T20:00:00.000Z',
      state: 'not_started',
      mine: H2hPickDto(homeGoals: 0, awayGoals: 0, isDouble: false),
      theirsHidden: true,
    ),
  ],
);

// NKtmd10 data
const FriendDuelTeamRoundDto _teamRound = FriendDuelTeamRoundDto(
  round: 2,
  status: 'live',
  teamId: 't-1',
  opponentTeamId: 't-2',
  teammateIds: ['u-2'],
  opponentIds: ['u-4'],
  fixtures: [
    FriendDuelTeamRoundFixtureDto(
      fixtureId: 'f-1',
      homeTeam: 'Home',
      awayTeam: 'Away',
      kickoffAt: '2026-12-13T17:00:00.000Z',
      state: 'live',
      mine: H2hPickDto(homeGoals: 2, awayGoals: 1, isDouble: true),
      picks: [
        FriendDuelPlayerPickDto(
          userId: 'u-2',
          pick: H2hPickDto(homeGoals: 1, awayGoals: 1, isDouble: false),
        ),
        FriendDuelPlayerPickDto(
          userId: 'u-4',
          pick: H2hPickDto(homeGoals: 0, awayGoals: 2, isDouble: false),
        ),
      ],
      picksHidden: false,
    ),
    FriendDuelTeamRoundFixtureDto(
      fixtureId: 'f-2',
      homeTeam: 'Home 2',
      awayTeam: 'Away 2',
      kickoffAt: '2026-12-13T20:00:00.000Z',
      state: 'not_started',
      mine: H2hPickDto(homeGoals: 0, awayGoals: 0, isDouble: false),
      picksHidden: true,
    ),
  ],
);

const FriendDuelTeamDto _team = FriendDuelTeamDto(
  id: 't-1',
  name: 'Lions',
  leaderId: 'u-1',
);

// NKtlg08 data
const FriendDuelTiesDto _ties = FriendDuelTiesDto(
  stageCount: 2,
  ties: [
    FriendDuelTieDto(
      id: 'tie-1',
      stage: 1,
      place: 0,
      firstTeamId: 't-1',
      secondTeamId: 't-2',
      firstTotal: 12,
      secondTotal: 16,
      winnerTeamId: 't-2',
      decidedBy: 'aggregate',
      legs: [
        FriendDuelTieLegDto(
          legNo: 1,
          round: 1,
          hostTeamId: 't-1',
          firstPoints: 8,
          secondPoints: 9,
        ),
        FriendDuelTieLegDto(
          legNo: 2,
          round: 2,
          hostTeamId: 't-2',
          firstPoints: 4,
          secondPoints: 7,
        ),
      ],
    ),
    FriendDuelTieDto(
      id: 'tie-2',
      stage: 1,
      place: 1,
      firstTeamId: 't-3',
      winnerTeamId: 't-3',
      decidedBy: 'bye',
    ),
  ],
);

void main() {
  test('list reads GET /groups/{id}/duels', () async {
    final ctx = buildTransport(
      (_) async => okJson(const FriendDuelListDto(duels: [_duel]).toJson()),
      token: 'jwt-abc',
    );

    final result = await FriendDuelsApi(ctx.transport).list('g-1');

    expect((result as Ok<FriendDuelListDto>).value.duels, [_duel]);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/groups/g-1/duels');
    expect(req.headers['authorization'], 'Bearer jwt-abc');
  });

  test('create posts the name and size and reads the room', () async {
    final ctx = buildTransport((_) async => okJson(_duel.toJson()));

    final result = await FriendDuelsApi(
      ctx.transport,
    ).create('g-1', name: 'Room A', size: 10);

    expect((result as Ok<FriendDuelDto>).value, _duel);
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/groups/g-1/duels');
    expect(
      jsonDecode(req.body),
      const CreateFriendDuelRequestDto(name: 'Room A', size: 10).toJson(),
    );
  });

  test('sheet reads GET /groups/{id}/duels/{duelId}', () async {
    final ctx = buildTransport((_) async => okJson(_sheet.toJson()));

    final result = await FriendDuelsApi(ctx.transport).sheet('g-1', 'd-1');

    expect((result as Ok<FriendDuelSheetDto>).value, _sheet);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/groups/g-1/duels/d-1');
  });

  test('join posts to /join and reads the room page', () async {
    final ctx = buildTransport((_) async => okJson(_sheet.toJson()));

    final result = await FriendDuelsApi(ctx.transport).join('g-1', 'd-1');

    expect((result as Ok<FriendDuelSheetDto>).value, _sheet);
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/groups/g-1/duels/d-1/join');
  });

  test('leave posts to /leave', () async {
    final ctx = buildTransport((_) async => okJson(const {'left': true}));

    final result = await FriendDuelsApi(ctx.transport).leave('g-1', 'd-1');

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/groups/g-1/duels/d-1/leave');
  });

  test('cancel posts to /cancel', () async {
    final ctx = buildTransport((_) async => okJson(const {'cancelled': true}));

    final result = await FriendDuelsApi(ctx.transport).cancel('g-1', 'd-1');

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/groups/g-1/duels/d-1/cancel');
  });

  test('ids stay one path segment each', () async {
    final ctx = buildTransport((_) async => okJson(const {'left': true}));

    await FriendDuelsApi(ctx.transport).leave('g/1', 'd?2');

    expect(ctx.captured.single.url.pathSegments, [
      'groups',
      'g/1',
      'duels',
      'd?2',
      'leave',
    ]);
    expect(ctx.captured.single.url.hasQuery, isFalse);
  });

  test('the paused switch arrives as its own error code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(409, 'friend_duels.paused', 'Paused'),
    );

    final result = await FriendDuelsApi(ctx.transport).list('g-1');

    expect(
      (result as Err<FriendDuelListDto>).error.code,
      'friend_duels.paused',
    );
  });

  test('a refused cancel keeps the server code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(401, 'friend_duel.not_creator', 'No'),
    );

    final result = await FriendDuelsApi(ctx.transport).cancel('g-1', 'd-1');

    expect((result as Err<bool>).error.code, 'friend_duel.not_creator');
  });

  // NKfdl26b4 tests
  test('round reads GET /groups/{id}/duels/{duelId}/rounds/{n}', () async {
    final ctx = buildTransport(
      (_) async => okJson(_round.toJson()),
      token: 'jwt-abc',
    );

    final result = await FriendDuelsApi(ctx.transport).round('g-1', 'd-1', 3);

    expect((result as Ok<FriendDuelRoundDto>).value, _round);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/groups/g-1/duels/d-1/rounds/3');
    expect(req.headers['authorization'], 'Bearer jwt-abc');
  });

  test('round keeps a hidden opponent pick hidden', () async {
    final ctx = buildTransport((_) async => okJson(_round.toJson()));

    final result = await FriendDuelsApi(ctx.transport).round('g-1', 'd-1', 3);

    final fixtures = (result as Ok<FriendDuelRoundDto>).value.fixtures;
    expect(fixtures.first.theirs, isNotNull);
    expect(fixtures.last.theirs, isNull);
    expect(fixtures.last.theirsHidden, isTrue);
  });

  test('round of a secret opponent carries no opponent', () async {
    const secret = FriendDuelRoundDto(
      round: 1,
      status: 'upcoming',
      opponentHidden: true,
      fixtures: [],
    );
    final ctx = buildTransport((_) async => okJson(secret.toJson()));

    final result = await FriendDuelsApi(ctx.transport).round('g-1', 'd-1', 1);

    final read = (result as Ok<FriendDuelRoundDto>).value;
    expect(read.opponentHidden, isTrue);
    expect(read.opponentUserId, isNull);
  });

  test('round ids and number stay one path segment each', () async {
    final ctx = buildTransport((_) async => okJson(_round.toJson()));

    await FriendDuelsApi(ctx.transport).round('g/1', 'd?2', 3);

    expect(ctx.captured.single.url.pathSegments, [
      'groups',
      'g/1',
      'duels',
      'd?2',
      'rounds',
      '3',
    ]);
    expect(ctx.captured.single.url.hasQuery, isFalse);
  });

  test('a round of another player keeps the server code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(401, 'friend_duel.not_your_round', 'No'),
    );

    final result = await FriendDuelsApi(ctx.transport).round('g-1', 'd-1', 2);

    expect(
      (result as Err<FriendDuelRoundDto>).error.code,
      'friend_duel.not_your_round',
    );
  });

  // NKtmd10 tests
  test('create of a team room sends its mode and its team size', () async {
    final ctx = buildTransport((_) async => okJson(_duel.toJson()));

    await FriendDuelsApi(ctx.transport).create(
      'g-1',
      name: 'Cup',
      size: 24,
      mode: FriendDuelDto.modeTeams,
      teamSize: 6,
    );

    expect(
      jsonDecode(ctx.captured.single.body),
      const CreateFriendDuelRequestDto(
        name: 'Cup',
        size: 24,
        mode: FriendDuelDto.modeTeams,
        teamSize: 6,
      ).toJson(),
    );
  });

  test('create of an individual room sends no team size', () async {
    final ctx = buildTransport((_) async => okJson(_duel.toJson()));

    await FriendDuelsApi(ctx.transport).create('g-1', name: 'Room A', size: 10);

    final body = jsonDecode(ctx.captured.single.body) as Map<String, Object?>;
    expect(body['mode'], FriendDuelDto.modeIndividual);
    expect(body.containsKey('team_size'), isFalse);
  });

  test('teamRound reads GET /groups/{id}/duels/{duelId}/rounds/{n}', () async {
    final ctx = buildTransport(
      (_) async => okJson(_teamRound.toJson()),
      token: 'jwt-abc',
    );

    final result = await FriendDuelsApi(
      ctx.transport,
    ).teamRound('g-1', 'd-1', 2);

    expect((result as Ok<FriendDuelTeamRoundDto>).value, _teamRound);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/groups/g-1/duels/d-1/rounds/2');
    expect(req.headers['authorization'], 'Bearer jwt-abc');
  });

  test(
    'teamRound keeps the picks of a fixture not kicked off hidden',
    () async {
      final ctx = buildTransport((_) async => okJson(_teamRound.toJson()));

      final result = await FriendDuelsApi(
        ctx.transport,
      ).teamRound('g-1', 'd-1', 2);

      final fixtures = (result as Ok<FriendDuelTeamRoundDto>).value.fixtures;
      expect(fixtures.first.picksHidden, isFalse);
      expect(fixtures.first.picks.map((p) => p.userId), ['u-2', 'u-4']);
      expect(fixtures.last.picksHidden, isTrue);
      expect(fixtures.last.picks, isEmpty);
    },
  );

  test('teamRound of a secret opposing team carries no team', () async {
    const secret = FriendDuelTeamRoundDto(
      round: 1,
      status: 'upcoming',
      teamId: 't-1',
      opponentHidden: true,
      teammateIds: ['u-2'],
      fixtures: <FriendDuelTeamRoundFixtureDto>[],
    );
    final ctx = buildTransport((_) async => okJson(secret.toJson()));

    final result = await FriendDuelsApi(
      ctx.transport,
    ).teamRound('g-1', 'd-1', 1);

    final read = (result as Ok<FriendDuelTeamRoundDto>).value;
    expect(read.opponentHidden, isTrue);
    expect(read.opponentTeamId, isNull);
    expect(read.opponentIds, isEmpty);
    expect(read.teammateIds, ['u-2']);
  });

  test('teamRound ids and number stay one path segment each', () async {
    final ctx = buildTransport((_) async => okJson(_teamRound.toJson()));

    await FriendDuelsApi(ctx.transport).teamRound('g/1', 'd?2', 2);

    expect(ctx.captured.single.url.pathSegments, [
      'groups',
      'g/1',
      'duels',
      'd?2',
      'rounds',
      '2',
    ]);
    expect(ctx.captured.single.url.hasQuery, isFalse);
  });

  test('a refused teamRound keeps the server code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(400, 'friend_duel.round_invalid', 'No'),
    );

    final result = await FriendDuelsApi(
      ctx.transport,
    ).teamRound('g-1', 'd-1', 9);

    expect(
      (result as Err<FriendDuelTeamRoundDto>).error.code,
      'friend_duel.round_invalid',
    );
  });

  test('openTeam posts the name to /teams and reads the team', () async {
    final ctx = buildTransport(
      (_) async => okJson(_team.toJson()),
      token: 'jwt-abc',
    );

    final result = await FriendDuelsApi(
      ctx.transport,
    ).openTeam('g-1', 'd-1', name: 'Lions');

    expect((result as Ok<FriendDuelTeamDto>).value, _team);
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/groups/g-1/duels/d-1/teams');
    expect(req.headers['authorization'], 'Bearer jwt-abc');
    expect(jsonDecode(req.body), {'name': 'Lions'});
  });

  test('addTeamMember posts the player to the team', () async {
    final ctx = buildTransport((_) async => okJson(const {'added': true}));

    final result = await FriendDuelsApi(
      ctx.transport,
    ).addTeamMember('g-1', 'd-1', 't-1', userId: 'u-2');

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/groups/g-1/duels/d-1/teams/t-1/members');
    expect(jsonDecode(req.body), {'user_id': 'u-2'});
  });

  test('removeTeamMember deletes the player with no body', () async {
    final ctx = buildTransport((_) async => okJson(const {'removed': true}));

    final result = await FriendDuelsApi(
      ctx.transport,
    ).removeTeamMember('g-1', 'd-1', 't-1', 'u-2');

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'DELETE');
    expect(req.url.path, '/groups/g-1/duels/d-1/teams/t-1/members/u-2');
    expect(req.body, isEmpty);
  });

  test('an answer without added or removed true reads as false', () async {
    final ctx = buildTransport((_) async => okJson(const <String, Object?>{}));
    final api = FriendDuelsApi(ctx.transport);

    final added = await api.addTeamMember('g-1', 'd-1', 't-1', userId: 'u-2');
    final removed = await api.removeTeamMember('g-1', 'd-1', 't-1', 'u-2');

    expect((added as Ok<bool>).value, isFalse);
    expect((removed as Ok<bool>).value, isFalse);
  });

  test('team ids stay one path segment each', () async {
    final ctx = buildTransport(
      (_) async => okJson(const {'added': true, 'removed': true}),
    );
    final api = FriendDuelsApi(ctx.transport);

    await api.addTeamMember('g/1', 'd?2', 't?3', userId: 'u/4');
    await api.removeTeamMember('g/1', 'd?2', 't?3', 'u/4');

    expect(ctx.captured.first.url.pathSegments, [
      'groups',
      'g/1',
      'duels',
      'd?2',
      'teams',
      't?3',
      'members',
    ]);
    expect(ctx.captured.last.url.pathSegments, [
      'groups',
      'g/1',
      'duels',
      'd?2',
      'teams',
      't?3',
      'members',
      'u/4',
    ]);
    expect(ctx.captured.first.url.hasQuery, isFalse);
    expect(ctx.captured.last.url.hasQuery, isFalse);
  });

  // NKtlg08 tests
  test('ties reads GET /groups/{id}/duels/{duelId}/ties', () async {
    final ctx = buildTransport(
      (_) async => okJson(_ties.toJson()),
      token: 'jwt-abc',
    );

    final result = await FriendDuelsApi(ctx.transport).ties('g-1', 'd-1');

    expect((result as Ok<FriendDuelTiesDto>).value, _ties);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/groups/g-1/duels/d-1/ties');
    expect(req.headers['authorization'], 'Bearer jwt-abc');
  });

  test('ties of a room with no draw yet are empty', () async {
    final ctx = buildTransport(
      (_) async => okJson(const FriendDuelTiesDto(stageCount: 0).toJson()),
    );

    final result = await FriendDuelsApi(ctx.transport).ties('g-1', 'd-1');

    expect((result as Ok<FriendDuelTiesDto>).value.ties, isEmpty);
  });

  test('ties ids stay one path segment each', () async {
    final ctx = buildTransport((_) async => okJson(_ties.toJson()));

    await FriendDuelsApi(ctx.transport).ties('g/1', 'd?2');

    expect(ctx.captured.single.url.pathSegments, [
      'groups',
      'g/1',
      'duels',
      'd?2',
      'ties',
    ]);
    expect(ctx.captured.single.url.hasQuery, isFalse);
  });

  test('a refused ties read keeps the server code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(409, 'friend_duels.paused', 'Paused'),
    );

    final result = await FriendDuelsApi(ctx.transport).ties('g-1', 'd-1');

    expect(
      (result as Err<FriendDuelTiesDto>).error.code,
      'friend_duels.paused',
    );
  });

  test('a refused team action keeps the server code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(409, 'friend_duel.teams_full', 'No'),
    );
    final api = FriendDuelsApi(ctx.transport);

    final opened = await api.openTeam('g-1', 'd-1', name: 'Lions');
    final added = await api.addTeamMember('g-1', 'd-1', 't-1', userId: 'u-2');
    final removed = await api.removeTeamMember('g-1', 'd-1', 't-1', 'u-2');

    expect(
      (opened as Err<FriendDuelTeamDto>).error.code,
      'friend_duel.teams_full',
    );
    expect((added as Err<bool>).error.code, 'friend_duel.teams_full');
    expect((removed as Err<bool>).error.code, 'friend_duel.teams_full');
  });
}
