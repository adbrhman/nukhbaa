/// NK452b: `AdminApi.ownerH2hPoints` and `addOwnerH2hPoints` against the
/// shapes `/owner/h2h-points` answers.
library;

import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:contracts/contracts.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

void main() {
  test('GET reads the moved players and the additions', () async {
    final ctx = buildTransport(
      (_) async => okJson(const <String, Object?>{
        'players': [
          {'user_id': 'u1', 'email': null, 'display_name': 'Sami'},
        ],
        'entries': [
          {
            'user_id': 'u1',
            'points': -2,
            'reason': 'fix',
            'created_at': '2027-01-05T10:00:00.000Z',
          },
        ],
      }),
    );

    final result = await AdminApi(
      ctx.transport,
    ).ownerH2hPoints(month: '2027-01-01');

    final sheet = (result as Ok<H2hOwnerPointsDto>).value;
    expect(sheet.players.single.displayName, 'Sami');
    expect(sheet.players.single.email, isNull);
    expect(sheet.entries.single.points, -2);
    final req = ctx.captured.single;
    expect(req.method, 'GET');
    expect(req.url.path, '/owner/h2h-points');
    expect(req.url.queryParameters['month'], '2027-01-01');
  });

  test('POST sends the four fields', () async {
    final ctx = buildTransport(
      (_) async => okJson(const <String, Object?>{'added': true}),
    );

    final result = await AdminApi(ctx.transport).addOwnerH2hPoints(
      month: '2027-01-01',
      userId: 'u1',
      points: 3,
      reason: 'moved',
    );

    expect((result as Ok<bool>).value, isTrue);
    final req = ctx.captured.single;
    expect(req.method, 'POST');
    expect(req.url.path, '/owner/h2h-points');
    expect(jsonDecode(req.body), {
      'month': '2027-01-01',
      'user_id': 'u1',
      'points': 3,
      'reason': 'moved',
    });
  });

  test('a refusal arrives with its code', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(400, 'h2h.points_invalid', 'bad'),
    );

    final result = await AdminApi(ctx.transport).addOwnerH2hPoints(
      month: '2027-01-01',
      userId: 'u1',
      points: 0,
      reason: 'x',
    );

    expect((result as Err<bool>).error.code, 'h2h.points_invalid');
  });
}
