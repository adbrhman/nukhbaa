import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

// NKfdl23
const OwnerFriendDuelDto _row = OwnerFriendDuelDto(
  duel: FriendDuelDto(
    id: 'd-1',
    groupId: 'g-1',
    name: 'Room A',
    size: 10,
    status: 'awaiting_approval',
    memberCount: 10,
    creatorId: 'u-1',
    creatorName: 'Sami',
    createdAt: '2026-12-12T10:00:00.000Z',
  ),
  groupName: 'Group A',
);

typedef _Action =
    Future<Result<bool>> Function(OwnerFriendDuelsApi api, String duelId);

void main() {
  test('list reads GET /owner/friend-duels', () async {
    final ctx = buildTransport(
      (_) async => okJson(const OwnerFriendDuelListDto(duels: [_row]).toJson()),
      token: 'jwt-owner',
    );

    final result = await OwnerFriendDuelsApi(ctx.transport).list();

    expect((result as Ok<OwnerFriendDuelListDto>).value.duels, [_row]);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/owner/friend-duels');
    expect(req.headers['authorization'], 'Bearer jwt-owner');
  });

  final actions = <(String, String, _Action)>[
    ('approve', 'approved', (api, id) => api.approve(id)),
    ('reject', 'rejected', (api, id) => api.reject(id)),
    ('suspend', 'suspended', (api, id) => api.suspend(id)),
    ('resume', 'resumed', (api, id) => api.resume(id)),
    ('delete', 'deleted', (api, id) => api.delete(id)),
  ];
  for (final (verb, flag, act) in actions) {
    test('$verb posts to /$verb and reads $flag', () async {
      final ctx = buildTransport((_) async => okJson({flag: true}));

      final result = await act(OwnerFriendDuelsApi(ctx.transport), 'd-1');

      expect((result as Ok<bool>).value, isTrue);
      final req = ctx.captured.single;
      expect(req.method, 'POST');
      expect(req.url.path, '/owner/friend-duels/d-1/$verb');
    });
  }

  test('a duel id stays one path segment', () async {
    final ctx = buildTransport((_) async => okJson(const {'approved': true}));

    await OwnerFriendDuelsApi(ctx.transport).approve('d/1?x');

    expect(ctx.captured.single.url.pathSegments, [
      'owner',
      'friend-duels',
      'd/1?x',
      'approve',
    ]);
    expect(ctx.captured.single.url.hasQuery, isFalse);
  });

  test('a refused approval keeps the server code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(409, 'friend_duel.players_changed', 'Again'),
    );

    final result = await OwnerFriendDuelsApi(ctx.transport).approve('d-1');

    expect((result as Err<bool>).error.code, 'friend_duel.players_changed');
  });
}
