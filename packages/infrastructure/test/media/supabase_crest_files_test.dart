import 'dart:convert';
import 'dart:typed_data';

import 'package:application/application.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// A PNG's signature and a few more bytes: Storage sees only the bytes.
final Uint8List _png = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  1,
  2,
  3,
]);

const String _path = 'teams/42.1a2b3c4d.png';

SupabaseCrestFiles _files(http.Client client) =>
    SupabaseCrestFiles.fromEnv(const <String, String>{
      'NUKHBA_SUPABASE_SERVICE_KEY': 'sb_secret_abc',
      'NUKHBA_SUPABASE_PROJECT_REF': 'ref123',
    }, client)!;

void main() {
  test('a team crest is put in the public bucket as a PNG', () async {
    final sent = <http.Request>[];
    final CrestFileUploader uploader = _files(
      MockClient((request) async {
        sent.add(request);
        return http.Response(jsonEncode(<String, String>{'Key': 'x'}), 200);
      }),
    );

    final result = await uploader.put(_path, _png);

    expect(result, isA<Ok<void>>());
    final request = sent.single;
    expect(request.method, 'POST');
    expect(
      request.url.toString(),
      'https://ref123.supabase.co/storage/v1/object/crests/$_path',
    );
    expect(request.headers['apikey'], 'sb_secret_abc');
    expect(request.headers['content-type'], 'image/png');
    expect(request.headers['x-upsert'], 'true');
    expect(request.bodyBytes, _png);
  });

  test('a refusal or a dead network is a transient error', () async {
    final refused = await _files(
      MockClient((_) async => http.Response('{}', 403)),
    ).put(_path, _png);
    final AppError error = (refused as Err<void>).error;
    expect(error.code, 'storage.refused');
    expect(error.kind, ErrorKind.transient);

    final down = await _files(
      MockClient((_) async => throw Exception('no route')),
    ).put(_path, _png);
    expect((down as Err<void>).error.code, 'storage.unreachable');
  });

  test('the same adapter still erases from the bucket crests', () async {
    final sent = <http.Request>[];
    final CrestFileEraser eraser = _files(
      MockClient((request) async {
        sent.add(request);
        return http.Response('[]', 200);
      }),
    );

    final result = await eraser.erase('clubs/arsenal.1a2b3c4d.png');

    expect(result, isA<Ok<void>>());
    final request = sent.single;
    expect(request.method, 'DELETE');
    expect(
      request.url.toString(),
      'https://ref123.supabase.co/storage/v1/object/crests',
    );
    expect(jsonDecode(request.body), <String, Object>{
      'prefixes': <String>['clubs/arsenal.1a2b3c4d.png'],
    });
  });

  test('without the secret key or the project there is no adapter', () {
    final client = MockClient((_) async => http.Response('', 200));
    expect(
      SupabaseCrestFiles.fromEnv(const <String, String>{
        'NUKHBA_SUPABASE_PROJECT_REF': 'ref123',
      }, client),
      isNull,
    );
    expect(
      SupabaseCrestFiles.fromEnv(const <String, String>{
        'NUKHBA_SUPABASE_SERVICE_KEY': 'sb_secret_abc',
      }, client),
      isNull,
    );
  });
}
