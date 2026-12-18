import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

/// `AdminApi.exportPlayerDetails` by participant id (NK430): the query
/// says which kind of id rides the path.
void main() {
  test('byParticipant adds id_kind=participant to the query', () async {
    final ctx = buildTransport(
      (_) async => http.Response.bytes(const [1, 2, 3], 200),
    );

    final result = await AdminApi(ctx.transport).exportPlayerDetails(
      '55555555-5555-4555-8555-555555555555',
      scope: 'all',
      format: 'xlsx',
      byParticipant: true,
    );

    expect((result as Ok<Uint8List?>).value, [1, 2, 3]);
    final sent = ctx.captured.single;
    expect(
      sent.url.path,
      '/admin/participants/55555555-5555-4555-8555-555555555555/export',
    );
    expect(sent.url.queryParameters['scope'], 'all');
    expect(sent.url.queryParameters['format'], 'xlsx');
    expect(sent.url.queryParameters['id_kind'], 'participant');
  });

  test('without it the query carries no id_kind', () async {
    final ctx = buildTransport(
      (_) async => http.Response.bytes(const [1], 200),
    );

    await AdminApi(ctx.transport).exportPlayerDetails(
      '88888888-8888-8888-8888-888888888888',
      scope: 'all',
      format: 'pdf',
    );

    expect(ctx.captured.single.url.queryParameters['id_kind'], isNull);
  });
}
