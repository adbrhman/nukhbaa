import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

Map<String, Object?> _group(String system) => <String, Object?>{
  'schema_version': 1,
  'id': 'g-1',
  'name': 'Office',
  'owner_id': 'u-1',
  'invite_code': 'ABCD23EFGH',
  'created_at': '2026-12-14T10:00:00.000Z',
  'member_count': 1,
  'system': system,
};

void main() {
  test('POST /groups sends the name and the chosen system', () async {
    final ctx = buildTransport(
      (_) async => okJson(_group('weekly')),
      token: 'jwt-abc',
    );

    final result = await GroupsApi(
      ctx.transport,
    ).createGroup('Office', system: 'weekly');

    expect((result as Ok<GroupDto>).value.system, 'weekly');
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/groups');
    expect(jsonDecode(req.body), <String, Object?>{
      'name': 'Office',
      'system': 'weekly',
    });
  });

  test('a group created without a system is monthly', () async {
    final ctx = buildTransport(
      (_) async => okJson(_group('monthly')),
      token: 'jwt-abc',
    );

    await GroupsApi(ctx.transport).createGroup('Office');

    expect(jsonDecode(ctx.captured.single.body), <String, Object?>{
      'name': 'Office',
      'system': 'monthly',
    });
  });
}
