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
}
