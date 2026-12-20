import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'support/mock_transport.dart';

/// A call may ask for more time than the transport's default (tmo10a): the
/// one-player export builds a PDF that takes about 35 s on the server, and
/// the default 35 s cut it off. Only that call is lengthened; a transport
/// built without a timeout stays without one.
void main() {
  Future<http.Response> slowBytes(http.Request request) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return http.Response.bytes(const [1, 2, 3], 200);
  }

  test('the default timeout cuts a slow bytes call off', () async {
    final ctx = buildTransport(
      slowBytes,
      requestTimeout: const Duration(milliseconds: 50),
    );

    final result = await ctx.transport.getBytes('/slow');

    expect((result as Err<Uint8List?>).error.code, apiErrorTimeout);
  });

  test('a call that asks for longer outlives the default', () async {
    final ctx = buildTransport(
      slowBytes,
      requestTimeout: const Duration(milliseconds: 50),
    );

    final result = await ctx.transport.getBytes(
      '/slow',
      timeout: const Duration(seconds: 5),
    );

    expect((result as Ok<Uint8List?>).value, [1, 2, 3]);
  });

  test('a transport without a timeout stays without one', () async {
    // Not buildTransport: it turns a null timeout into its own 15 s.
    final transport = ApiTransport(
      baseUri: Uri.parse('https://api.test.example/'),
      httpClient: MockClient(slowBytes),
      tokenProvider: () async => 'jwt',
      requestTimeout: null,
    );

    final result = await transport.getBytes(
      '/slow',
      timeout: const Duration(milliseconds: 10),
    );

    expect((result as Ok<Uint8List?>).value, [1, 2, 3]);
  });

  test('the player export outlives a short default timeout', () async {
    final ctx = buildTransport(
      slowBytes,
      requestTimeout: const Duration(milliseconds: 50),
    );

    final result = await AdminApi(ctx.transport).exportPlayerDetails(
      '88888888-8888-8888-8888-888888888888',
      scope: 'all',
      format: 'pdf',
    );

    expect((result as Ok<Uint8List?>).value, [1, 2, 3]);
  });
}
