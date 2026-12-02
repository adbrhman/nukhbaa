import 'package:api_client/api_client.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

const String _team = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
const String _stored = 'teams/$_team.1a2b3c4d.png';

/// Script 400: the owner's team-crest upload (route 399b).
void main() {
  test('the PNG goes up as raw bytes and the stored path comes back', () async {
    final List<int> png = <int>[
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      7,
    ];
    final ctx = buildTransport(
      (_) async => okJson(const <String, Object?>{'path': _stored}),
    );

    final result = await AdminApi(ctx.transport).uploadTeamCrest(_team, png);

    expect((result as Ok<String>).value, _stored);
    final CapturedRequest sent = ctx.captured.single;
    expect(sent.method, 'POST');
    expect(sent.url.path, '/owner/crests/teams/$_team');
    expect(sent.request.bodyBytes, png);
    expect(sent.headers['content-type'], contains('image/png'));
    expect(sent.headers['authorization'], 'Bearer test-token');
  });

  test(
    'a file the server refuses comes back as its code and message',
    () async {
      final ctx = buildTransport(
        (_) async => errorEnvelope(400, 'crest.not_png', 'الملف ليس صورة PNG.'),
      );

      final result = await AdminApi(
        ctx.transport,
      ).uploadTeamCrest(_team, <int>[1, 2, 3]);

      final AppError error = (result as Err<String>).error;
      expect(error.code, 'crest.not_png');
      expect(error.message, contains('PNG'));
    },
  );

  test('an unknown team is its code, and the upload is not repeated', () async {
    final ctx = buildTransport(
      (_) async =>
          errorEnvelope(409, 'crest.team_not_found', 'الفريق غير موجود.'),
    );

    final result = await AdminApi(
      ctx.transport,
    ).uploadTeamCrest(_team, <int>[1, 2, 3]);

    expect((result as Err<String>).error.code, 'crest.team_not_found');
    expect(ctx.captured, hasLength(1));
  });
}
