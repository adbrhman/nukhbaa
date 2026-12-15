import 'package:application/application.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

final class _Gateway implements AuthGateway {
  final List<String> signUpEmails = <String>[];

  @override
  Future<Result<IssuedSession>> signUpWithPassword({
    required String email,
    required String password,
    required String displayName,
  }) async {
    signUpEmails.add(email);
    return const Result.ok(
      IssuedSession(
        accessToken: null,
        refreshToken: null,
        emailConfirmationRequired: true,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late _Gateway gateway;
  late RegisterWithPassword register;

  setUp(() {
    gateway = _Gateway();
    register = RegisterWithPassword(gateway);
  });

  test('a malformed email never reaches the identity provider', () async {
    final Result<IssuedSession> result = await register(
      email: 'abdulrhman@gmailcom',
      password: 'secret-123',
      displayName: 'عبد الرحمن العماري',
    );

    expect((result as Err<IssuedSession>).error.code, 'identity.email_invalid');
    expect(gateway.signUpEmails, isEmpty);
  });

  test('a well-formed email is trimmed and registered', () async {
    final Result<IssuedSession> result = await register(
      email: '  abdulrhman@gmail.com ',
      password: 'secret-123',
      displayName: 'عبد الرحمن العماري',
    );

    expect(result, isA<Ok<IssuedSession>>());
    expect(gateway.signUpEmails, <String>['abdulrhman@gmail.com']);
  });
}
