import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

void main() {
  test('DELETE /groups/{id}/members/me leaves the league', () async {
    final ctx = buildTransport(
      (_) async => okJson(const {'left': true}),
      token: 'jwt-abc',
    );

    final result = await GroupsApi(ctx.transport).leaveGroup('g-1');

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'DELETE');
    expect(req.url.path, '/groups/g-1/members/me');
  });

  test('DELETE /groups/{id}/members/{userId} removes a member', () async {
    final ctx = buildTransport(
      (_) async => okJson(const {'removed': true}),
      token: 'jwt-abc',
    );

    final result = await GroupsApi(ctx.transport).removeMember('g-1', 'u-2');

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'DELETE');
    expect(req.url.path, '/groups/g-1/members/u-2');
  });

  test('DELETE /groups/{id} deletes the league', () async {
    final ctx = buildTransport(
      (_) async => okJson(const {'deleted': true}),
      token: 'jwt-abc',
    );

    final result = await GroupsApi(ctx.transport).deleteGroup('g-1');

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'DELETE');
    expect(req.url.path, '/groups/g-1');
  });

  // NKsqd10f
  test('PATCH /groups/{id}/system changes the group system', () async {
    final ctx = buildTransport(
      (_) async => okJson(const <String, Object?>{
        'schema_version': 1,
        'id': 'g-1',
        'name': 'The Circle',
        'owner_id': 'u-1',
        'invite_code': 'ABCD23EFGH',
        'created_at': '2026-10-01T00:00:00.000Z',
        'member_count': 6,
        'system': 'duels',
      }),
      token: 'jwt-abc',
    );

    final result = await GroupsApi(ctx.transport).changeSystem('g-1', 'duels');

    final dto = (result as Ok<GroupDto>).value;
    expect(dto.system, 'duels');
    expect(dto.memberCount, 6);
    final req = ctx.captured.single;
    expect(req.method, 'PATCH');
    expect(req.url.path, '/groups/g-1/system');
    expect((jsonDecode(req.body) as Map<String, Object?>)['system'], 'duels');
  });
}
