import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:mocktail/mocktail.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/auth/register/index.dart' as route;

final class _FakeGateway implements AuthGateway {
  _FakeGateway(this._response);

  final Result<IssuedSession> _response;
  int signUps = 0;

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
  Future<Result<IssuedSession>> signInWithPassword({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<Result<IssuedSession>> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
  }) async {
    signUps++;
    return _response;
  }

  @override
  Future<Result<void>> requestPasswordReset({required String email}) =>
      throw UnimplementedError();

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

final class _FakeTargets implements AdminPushTargetReader {
  _FakeTargets(this._tokens);

  final List<String> _tokens;

  @override
  Future<Result<List<String>>> tokensForActiveAdmins() async =>
      Result.ok(List<String>.unmodifiable(_tokens));
}

final class _ThrowingTargets implements AdminPushTargetReader {
  final Completer<void> called = Completer<void>();

  @override
  Future<Result<List<String>>> tokensForActiveAdmins() async {
    if (!called.isCompleted) {
      called.complete();
    }
    throw StateError('boom');
  }
}

final class _FakeSender implements PushSender {
  final List<List<String>> tokens = <List<String>>[];
  final List<String> bodies = <String>[];
  final List<String?> links = <String?>[];
  final Completer<void> called = Completer<void>();

  @override
  Future<Result<List<String>>> send({
    required List<String> tokens,
    required String title,
    required String body,
    String? link,
  }) async {
    this.tokens.add(List<String>.from(tokens));
    bodies.add(body);
    links.add(link);
    if (!called.isCompleted) {
      called.complete();
    }
    return const Result.ok(<String>[]);
  }
}

class _MockRequestContext extends Mock implements RequestContext {}

class _MockRequest extends Mock implements Request {}

_MockRequestContext _wire(
  _FakeGateway gateway,
  _FakeSender sender,
  AdminPushTargetReader targets, {
  HttpMethod method = HttpMethod.post,
  String body = '',
}) {
  final root = Future<CompositionRoot>.value(
    CompositionRoot.forTesting(
      register: RegisterWithPassword(gateway),
      notifyNewUserRegistered: NotifyNewUserRegistered(
        targets: targets,
        sender: sender,
      ),
    ),
  );
  final request = _MockRequest();
  when(() => request.method).thenReturn(method);
  when(() => request.headers).thenReturn(const <String, String>{});
  when(request.body).thenAnswer((_) async => body);
  when(
    request.bytes,
  ).thenAnswer((_) => Stream<List<int>>.value(utf8.encode(body)));
  final context = _MockRequestContext();
  when(() => context.request).thenReturn(request);
  when(() => context.read<Future<CompositionRoot>>()).thenAnswer((_) => root);
  return context;
}

IssuedSession _session({required bool confirmationRequired}) => IssuedSession(
  accessToken: confirmationRequired ? null : 'access-r',
  refreshToken: confirmationRequired ? null : 'refresh-r',
  emailConfirmationRequired: confirmationRequired,
);

void main() {
  group('POST /auth/register', () {
    test('successful registration triggers an admin-only push', () async {
      final sender = _FakeSender();
      final context = _wire(
        _FakeGateway(Result.ok(_session(confirmationRequired: false))),
        sender,
        _FakeTargets(const <String>['admin-device']),
        body: jsonEncode({
          'email': 'new@example.com',
          'password': 'password-123',
          'display_name': 'New User',
        }),
      );

      final response = await route.onRequest(context);
      await sender.called.future;

      expect(response.statusCode, HttpStatus.ok);
      expect(sender.tokens.single, ['admin-device']);
      // Script 202: the push names the player and opens the new players.
      expect(sender.bodies.single, '«New User» · new@example.com');
      expect(sender.links.single, 'new_players');
    });

    test('email-confirmation registrations still alert the admin', () async {
      final sender = _FakeSender();
      final context = _wire(
        _FakeGateway(Result.ok(_session(confirmationRequired: true))),
        sender,
        _FakeTargets(const <String>['admin-device']),
        body: jsonEncode({
          'email': 'confirm@example.com',
          'password': 'password-123',
          'display_name': 'Confirm User',
        }),
      );

      final response = await route.onRequest(context);
      await sender.called.future;

      expect(response.statusCode, HttpStatus.badRequest);
      expect(sender.tokens.single, ['admin-device']);
    });

    test('a failing admin push never breaks the signup', () async {
      final sender = _FakeSender();
      final targets = _ThrowingTargets();
      final context = _wire(
        _FakeGateway(Result.ok(_session(confirmationRequired: false))),
        sender,
        targets,
        body: jsonEncode({
          'email': 'boom@example.com',
          'password': 'password-123',
          'display_name': 'Boom User',
        }),
      );

      final response = await route.onRequest(context);
      await targets.called.future;
      await Future<void>.delayed(Duration.zero);

      expect(response.statusCode, HttpStatus.ok);
      expect(sender.tokens, isEmpty);
    });

    // Decided 2026-11-02: a new account's name is two-part.
    test('a one-word name is refused before the account is made', () async {
      final sender = _FakeSender();
      final gateway = _FakeGateway(
        Result.ok(_session(confirmationRequired: false)),
      );
      final context = _wire(
        gateway,
        sender,
        _FakeTargets(const <String>['admin-device']),
        body: jsonEncode({
          'email': 'single@example.com',
          'password': 'password-123',
          'display_name': 'خالد',
        }),
      );

      final response = await route.onRequest(context);
      final body = (await response.json() as Map<Object?, Object?>)
          .cast<String, Object?>();

      expect(response.statusCode, HttpStatus.badRequest);
      expect(body['code'], 'identity.display_name_not_two_part');
      expect(gateway.signUps, 0);
      expect(sender.tokens, isEmpty);
    });

    // Refined by the owner 2026-11-03.
    test('a surname alone or an alias is refused before the account is '
        'made', () async {
      var n = 0;
      for (final (String name, String code) in <(String, String)>[
        ('المغربي الرفاعي', 'identity.display_name_surname_first'),
        ('ملك الجمال', 'identity.display_name_alias'),
      ]) {
        final gateway = _FakeGateway(
          Result.ok(_session(confirmationRequired: false)),
        );
        final context = _wire(
          gateway,
          _FakeSender(),
          _FakeTargets(const <String>['admin-device']),
          body: jsonEncode({
            'email': 'alias${n++}@example.com',
            'password': 'password-123',
            'display_name': name,
          }),
        );

        final response = await route.onRequest(context);
        final body = (await response.json() as Map<Object?, Object?>)
            .cast<String, Object?>();

        expect(response.statusCode, HttpStatus.badRequest, reason: name);
        expect(body['code'], code, reason: name);
        expect(body['message'], contains('محمد العماري'), reason: name);
        expect(gateway.signUps, 0, reason: name);
      }
    });

    test('rejected registration never triggers the admin push', () async {
      final sender = _FakeSender();
      final context = _wire(
        _FakeGateway(
          const Result.err(AppError.validation('auth.rejected', 'rejected')),
        ),
        sender,
        _FakeTargets(const <String>['admin-device']),
        body: jsonEncode({
          'email': 'rejected@example.com',
          'password': 'password-123',
          'display_name': 'Rejected User',
        }),
      );

      final response = await route.onRequest(context);

      expect(response.statusCode, HttpStatus.badRequest);
      expect(sender.tokens, isEmpty);
    });
  });
}
