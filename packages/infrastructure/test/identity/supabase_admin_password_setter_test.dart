import 'dart:convert';

import 'package:domain/domain.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _id = '0c0c0c0c-0c0c-4c0c-8c0c-0c0c0c0c0c0c';

SupabaseAdminPasswordSetter _setter(
  http.Client client, {
  String key = 'sb_secret_abc',
}) => SupabaseAdminPasswordSetter(
  gotrueUri: Uri.parse('https://ref123.supabase.co/auth/v1/'),
  serviceKey: key,
  httpClient: client,
);

void main() {
  test('the password is put on the account with the secret key', () async {
    final sent = <http.Request>[];
    final result = await _setter(
      MockClient((request) async {
        sent.add(request);
        return http.Response('{}', 200);
      }),
    ).setPassword(const UserId(_id), 'Abcd2345efgh67');

    expect(result, isA<Ok<void>>());
    final request = sent.single;
    expect(request.method, 'PUT');
    expect(
      request.url.toString(),
      'https://ref123.supabase.co/auth/v1/admin/users/$_id',
    );
    expect(request.headers['apikey'], 'sb_secret_abc');
    expect(request.headers.containsKey('authorization'), isFalse);
    expect(jsonDecode(request.body), {'password': 'Abcd2345efgh67'});
  });

  test('a legacy service_role JWT goes in Authorization too', () async {
    final sent = <http.Request>[];
    await _setter(
      MockClient((request) async {
        sent.add(request);
        return http.Response('{}', 200);
      }),
      key: 'eyJhbGciOi.payload.sig',
    ).setPassword(const UserId(_id), 'Abcd2345efgh67');

    expect(
      sent.single.headers['authorization'],
      'Bearer eyJhbGciOi.payload.sig',
    );
  });

  test('404 is an unknown account, 422 a refused password', () async {
    final notFound = await _setter(
      MockClient((_) async => http.Response('{}', 404)),
    ).setPassword(const UserId(_id), 'Abcd2345efgh67');
    final weak = await _setter(
      MockClient((_) async => http.Response('{}', 422)),
    ).setPassword(const UserId(_id), 'Abcd2345efgh67');

    expect((notFound as Err<void>).error.code, 'admin.user_not_found');
    expect((weak as Err<void>).error.code, 'admin.password_rejected');
  });

  test(
    'an upstream failure is transient and never holds the password',
    () async {
      final failed = await _setter(
        MockClient((_) async => http.Response('boom Abcd2345efgh67', 500)),
      ).setPassword(const UserId(_id), 'Abcd2345efgh67');
      final down = await _setter(
        MockClient((_) async => throw http.ClientException('Abcd2345efgh67')),
      ).setPassword(const UserId(_id), 'Abcd2345efgh67');

      for (final Result<void> r in <Result<void>>[failed, down]) {
        final error = (r as Err<void>).error;
        expect(error.kind, ErrorKind.transient);
        expect(error.message, isNot(contains('Abcd2345efgh67')));
        expect('${error.cause}', isNot(contains('Abcd2345efgh67')));
      }
    },
  );

  test('fromEnv needs the secret key and the project ref', () {
    final client = MockClient((_) async => http.Response('{}', 200));
    expect(SupabaseAdminPasswordSetter.fromEnv(const {}, client), isNull);
    expect(
      SupabaseAdminPasswordSetter.fromEnv(const {
        'NUKHBA_SUPABASE_SERVICE_KEY': 'sb_secret_abc',
      }, client),
      isNull,
    );
    expect(
      SupabaseAdminPasswordSetter.fromEnv(const {
        'NUKHBA_SUPABASE_SERVICE_KEY': 'sb_secret_abc',
        'NUKHBA_SUPABASE_PROJECT_REF': 'ref12345',
      }, client),
      isNotNull,
    );
  });
}
