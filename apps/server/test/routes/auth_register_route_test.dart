import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/auth/register/index.dart' as route;

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

// Only the method is stubbed: reading the body or the composition root fails.
_MockRequestContext _wire(HttpMethod method) {
  final request = _MockRequest();
  when(() => request.method).thenReturn(method);
  final context = _MockRequestContext();
  when(() => context.request).thenReturn(request);
  return context;
}

void main() {
  group('POST /auth/register (NKsgn02a)', () {
    test('no e-mail account is made: the answer points to Google', () async {
      final response = route.onRequest(_wire(HttpMethod.post));
      final body = (await response.json() as Map<Object?, Object?>)
          .cast<String, Object?>();

      expect(response.statusCode, HttpStatus.badRequest);
      expect(body['code'], 'auth.google_required');
      expect(body['message'], contains('Google'));
    });

    test('other methods are refused', () {
      final response = route.onRequest(_wire(HttpMethod.get));

      expect(response.statusCode, HttpStatus.methodNotAllowed);
    });
  });
}
