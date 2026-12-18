import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

/// `AdminApi.exportPlayerDetails` (NK429) over the real transport: the
/// bytes with the scope and the format in the query, and the refused
/// cases decoded from the envelope.
void main() {
  test('the bytes come back with the query it sends', () async {
    final ctx = buildTransport(
      (_) async => http.Response.bytes(const [1, 2, 3], 200),
    );

    final result = await AdminApi(ctx.transport).exportPlayerDetails(
      '88888888-8888-8888-8888-888888888888',
      scope: 'all',
      format: 'xlsx',
    );

    expect((result as Ok<Uint8List?>).value, [1, 2, 3]);
    final sent = ctx.captured.single;
    expect(sent.method, 'GET');
    expect(
      sent.url.path,
      '/admin/participants/88888888-8888-8888-8888-888888888888/export',
    );
    expect(sent.url.queryParameters['scope'], 'all');
    expect(sent.url.queryParameters['format'], 'xlsx');
  });

  test(
    'another admin is refused owner_only, decoded from the envelope',
    () async {
      final ctx = buildTransport(
        (_) async => errorEnvelope(
          409,
          'admin.owner_only',
          'Exporting a player details is for the owner alone',
        ),
      );

      final result = await AdminApi(ctx.transport).exportPlayerDetails(
        '88888888-8888-8888-8888-888888888888',
        scope: 'all',
        format: 'pdf',
      );

      expect((result as Err<Uint8List?>).error.code, 'admin.owner_only');
    },
  );

  test('a bad scope is 400 validation', () async {
    final ctx = buildTransport(
      (_) async => errorEnvelope(
        400,
        'admin.export_scope_unknown',
        'The export scope must be h2h, monthly, friends or all',
      ),
    );

    final result = await AdminApi(ctx.transport).exportPlayerDetails(
      '88888888-8888-8888-8888-888888888888',
      scope: 'nope',
      format: 'xlsx',
    );

    expect((result as Err<Uint8List?>).error.kind, ErrorKind.validation);
    expect(ctx.captured.single.url.queryParameters['scope'], 'nope');
  });
}
