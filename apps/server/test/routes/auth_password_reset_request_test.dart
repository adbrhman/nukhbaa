import 'dart:convert';
import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/request_scope.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/auth/password-reset/request/index.dart' as request_route;

/// An [AuthGateway] whose reset request answers [next], counting the calls.
final class _ResetGateway implements AuthGateway {
  _ResetGateway(this.next);

  Result<void> next;
  int requests = 0;
  String? lastEmail;

  @override
  Future<Result<void>> requestPasswordReset({required String email}) async {
    requests++;
    lastEmail = email;
    return next;
  }

  @override
  Future<Result<IssuedSession>> signInWithPassword({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<Result<IssuedSession>> signInWithIdToken({
    required String provider,
    required String idToken,
    String? nonce,
  }) => throw UnimplementedError();

  @override
  Future<Result<IssuedSession>> refreshSession({
    required String refreshToken,
  }) => throw UnimplementedError();

  @override
  Future<Result<IssuedSession>> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
  }) => throw UnimplementedError();

  @override
  Future<Result<void>> updatePassword({
    required String recoveryToken,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<Result<String>> verifyRecoveryCode({
    required String email,
    required String code,
  }) => throw UnimplementedError();
}

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

_MockRequestContext _wire(_ResetGateway gateway, Map<String, Object?> body) {
  final root = Future<CompositionRoot>.value(
    CompositionRoot.forTesting(
      requestPasswordReset: RequestPasswordReset(gateway),
    ),
  );
  final encoded = jsonEncode(body);
  final request = _MockRequest();
  when(() => request.method).thenReturn(HttpMethod.post);
  when(() => request.headers).thenReturn(const <String, String>{});
  when(request.body).thenAnswer((_) async => encoded);
  when(
    request.bytes,
  ).thenAnswer((_) => Stream<List<int>>.value(utf8.encode(encoded)));
  final context = _MockRequestContext();
  when(() => context.request).thenReturn(request);
  when(() => context.read<Future<CompositionRoot>>()).thenAnswer((_) => root);
  return context;
}

Future<Map<Object?, Object?>> _body(Response response) async =>
    await response.json() as Map<Object?, Object?>;

void main() {
  test('a reset request is acknowledged with the generic answer', () async {
    final gateway = _ResetGateway(const Result.ok(null));

    final response = await request_route.onRequest(
      _wire(gateway, {'email': '  ok@example.com '}),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect((await _body(response))['success'], true);
    expect(
      gateway.lastEmail,
      'ok@example.com',
      reason: 'the e-mail is trimmed',
    );
  });

  test('an address that is not an e-mail never reaches Supabase', () async {
    final gateway = _ResetGateway(const Result.ok(null));

    final response = await request_route.onRequest(
      _wire(gateway, {'email': 'not-an-email'}),
    );

    expect(response.statusCode, HttpStatus.badRequest);
    expect((await _body(response))['code'], 'auth.email_invalid');
    expect(gateway.requests, 0);
  });

  test('GoTrue refusing a second e-mail within a minute is a 429 with '
      'Retry-After, not a server error', () async {
    final gateway = _ResetGateway(
      const Result.err(
        AppError.transient(
          'auth.rate_limited',
          'For security purposes, you can only request this after 41 seconds.',
        ),
      ),
    );
    final scope = RequestScope('request-429');

    final response = await scope.run(
      () => request_route.onRequest(
        _wire(gateway, {'email': 'twice@example.com'}),
      ),
    );

    expect(response.statusCode, HttpStatus.tooManyRequests);
    expect(response.headers[HttpHeaders.retryAfterHeader], '60');
    expect((await _body(response))['code'], 'request.rate_limited');
    expect(gateway.requests, 1);
    expect(
      scope.serverError,
      isNull,
      reason: 'a 429 is not kept in the error log (EMY2)',
    );
  });

  test('any other failure of GoTrue keeps its 503 and is logged', () async {
    final gateway = _ResetGateway(
      const Result.err(AppError.transient('auth.upstream_error', 'down')),
    );
    final scope = RequestScope('request-503');

    final response = await scope.run(
      () => request_route.onRequest(
        _wire(gateway, {'email': 'down@example.com'}),
      ),
    );

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect((await _body(response))['code'], 'auth.upstream_error');
    expect(scope.serverError?.code, 'auth.upstream_error');
  });
}
