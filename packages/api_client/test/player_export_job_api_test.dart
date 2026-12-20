import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

/// `AdminApi.exportPlayerFile` (tmo10c): the export as a job. The start is
/// answered at once, the status is asked until `ready`, the file comes in
/// one quick request; a dropped connection on mobile data is tried again
/// instead of ending the export.
void main() {
  const player = '88888888-8888-8888-8888-888888888888';
  const jobId = 'ab12ab12ab12ab12ab12ab12ab12ab12';
  const noWait = Duration.zero;

  http.Response json(int status, Map<String, Object?> body) => http.Response(
    jsonEncode(body),
    status,
    headers: const {'content-type': 'application/json'},
  );

  http.Response started() => json(202, {'job_id': jobId, 'status': 'running'});

  Future<Result<Uint8List?>> run(
    ({ApiTransport transport, List<CapturedRequest> captured}) ctx, {
    Duration giveUpAfter = const Duration(minutes: 5),
  }) => AdminApi(ctx.transport).exportPlayerFile(
    player,
    scope: 'all',
    format: 'pdf',
    byParticipant: true,
    month: '2026-12',
    pollEvery: noWait,
    giveUpAfter: giveUpAfter,
  );

  test('start, wait while running, then the file', () async {
    var asks = 0;
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') return started();
      if (request.url.path.endsWith('/file')) {
        return http.Response.bytes(const [1, 2, 3], 200);
      }
      asks++;
      return json(200, {'status': asks < 3 ? 'running' : 'ready'});
    });

    final result = await run(ctx);

    expect((result as Ok<Uint8List?>).value, [1, 2, 3]);
    final start = ctx.captured.first;
    expect(start.method, 'POST');
    expect(start.url.path, '/admin/participants/$player/export/jobs');
    expect(start.url.queryParameters, {
      'scope': 'all',
      'format': 'pdf',
      'id_kind': 'participant',
      'month': '2026-12',
    });
    expect(asks, 3);
    expect(
      ctx.captured.last.url.path,
      '/admin/participants/$player/export/jobs/$jobId/file',
    );
  });

  test('a failed job ends with the server code', () async {
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') return started();
      return json(200, {
        'status': 'failed',
        'code': 'admin.owner_only',
        'message': 'Exporting is for the owner alone',
      });
    });

    final result = await run(ctx);

    expect((result as Err<Uint8List?>).error.code, 'admin.owner_only');
  });

  test('a job the server forgot ends as gone', () async {
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') return started();
      return json(200, {'status': 'gone'});
    });

    final result = await run(ctx);

    expect((result as Err<Uint8List?>).error.code, 'admin.export_job_gone');
  });

  test('a refused start is the error, with no polling', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(503, 'admin.export_busy', 'Busy'),
    );

    final result = await run(ctx);

    expect((result as Err<Uint8List?>).error.code, 'admin.export_busy');
    expect(ctx.captured, hasLength(1));
  });

  test('a dropped connection on the start is tried again', () async {
    var posts = 0;
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') {
        posts++;
        if (posts == 1) throw http.ClientException('connection closed');
        return started();
      }
      if (request.url.path.endsWith('/file')) {
        return http.Response.bytes(const [9], 200);
      }
      return json(200, {'status': 'ready'});
    });

    final result = await run(ctx);

    expect((result as Ok<Uint8List?>).value, [9]);
    expect(posts, 2);
  });

  test('a status question lost on the network does not end it', () async {
    var asks = 0;
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') return started();
      if (request.url.path.endsWith('/file')) {
        return http.Response.bytes(const [7], 200);
      }
      asks++;
      // The transport repeats a lost GET once, so two failures in a row are
      // one lost question.
      if (asks <= 2) throw http.ClientException('connection closed');
      return json(200, {'status': 'ready'});
    });

    final result = await run(ctx);

    expect((result as Ok<Uint8List?>).value, [7]);
  });

  test('a file fetch lost on the network is tried again', () async {
    var fetches = 0;
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') return started();
      if (request.url.path.endsWith('/file')) {
        fetches++;
        if (fetches <= 2) throw http.ClientException('connection closed');
        return http.Response.bytes(const [5], 200);
      }
      return json(200, {'status': 'ready'});
    });

    final result = await run(ctx);

    expect((result as Ok<Uint8List?>).value, [5]);
  });

  test('a job that never finishes ends as too slow', () async {
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') return started();
      return json(200, {'status': 'running'});
    });

    final result = await run(
      ctx,
      giveUpAfter: const Duration(milliseconds: 30),
    );

    expect((result as Err<Uint8List?>).error.code, 'admin.export_job_slow');
  });

  test('a file the server no longer has is Ok(null)', () async {
    final ctx = buildTransport((request) async {
      if (request.method == 'POST') return started();
      if (request.url.path.endsWith('/file')) return bareStatus(404);
      return json(200, {'status': 'ready'});
    });

    final result = await run(ctx);

    expect((result as Ok<Uint8List?>).value, isNull);
  });
}
