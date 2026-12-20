import 'dart:math';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

const _owner = '0a0a0a0a-0a0a-4a0a-8a0a-0a0a0a0a0a0a';
const _backup = '0e0e0e0e-0e0e-4e0e-8e0e-0e0e0e0e0e0e';
const _otherAdmin = '0b0b0b0b-0b0b-4b0b-8b0b-0b0b0b0b0b0b';
const _player = '0c0c0c0c-0c0c-4c0c-8c0c-0c0c0c0c0c0c';
const _ghost = '0f0f0f0f-0f0f-4f0f-8f0f-0f0f0f0f0f0f';

final class _Owners implements OwnerNotices {
  const _Owners(this.seats, {this.fails = false});

  final Set<String> seats;
  final bool fails;

  @override
  Future<Result<UserId?>> ownerId() async => Result.ok(const UserId(_owner));

  @override
  Future<Result<bool>> isOwner(UserId user) async => fails
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(seats.contains(user.value));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

final class _Setter implements AccountPasswordSetter {
  final List<(String, String)> calls = <(String, String)>[];
  AppError? fail;

  @override
  Future<Result<void>> setPassword(UserId target, String password) async {
    calls.add((target.value, password));
    final AppError? error = fail;
    return error == null ? const Result.ok(null) : Result.err(error);
  }
}

final class _Users implements UserDirectory {
  @override
  Future<Result<User?>> findUser(UserId id) async => id.value == _ghost
      ? const Result.ok(null)
      : Result.ok(
          User(
            id: id,
            email: 'p@t.io',
            displayName: 'لاعب',
            role: PlatformRole.user,
            status: UserStatus.active,
          ),
        );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

AuthenticatedUser _principal(String id, PlatformRole role) =>
    AuthenticatedUser(userId: UserId(id), role: role);

OwnerResetPassword _useCase(
  _Setter setter, {
  Set<String> seats = const <String>{_owner, _backup},
  bool fails = false,
}) => OwnerResetPassword(
  setter: setter,
  users: _Users(),
  owner: _Owners(seats, fails: fails),
  newPassword: () => 'Abcd2345efgh67',
);

void main() {
  test('an owner seat sets a temporary password and gets it once', () async {
    final setter = _Setter();
    final result = await _useCase(setter).reset(
      principal: _principal(_owner, PlatformRole.admin),
      targetUserId: _player,
    );

    final issued = (result as Ok<IssuedTemporaryPassword>).value;
    expect(issued.password, 'Abcd2345efgh67');
    expect(issued.email, 'p@t.io');
    expect(setter.calls, <(String, String)>[(_player, 'Abcd2345efgh67')]);
  });

  test('an admin without a seat is refused and nothing is set', () async {
    final setter = _Setter();
    final result = await _useCase(setter).reset(
      principal: _principal(_otherAdmin, PlatformRole.admin),
      targetUserId: _player,
    );

    expect(
      (result as Err<IssuedTemporaryPassword>).error.code,
      'admin.owner_only',
    );
    expect(setter.calls, isEmpty);
  });

  test('a player is refused by the role gate', () async {
    final setter = _Setter();
    final result = await _useCase(setter).reset(
      principal: _principal(_player, PlatformRole.user),
      targetUserId: _player,
    );

    expect(result, isA<Err<IssuedTemporaryPassword>>());
    expect(setter.calls, isEmpty);
  });

  test('no owner seat is reset this way, not even a backup', () async {
    final setter = _Setter();
    final result = await _useCase(setter).reset(
      principal: _principal(_owner, PlatformRole.admin),
      targetUserId: _backup,
    );

    expect(
      (result as Err<IssuedTemporaryPassword>).error.code,
      'admin.cannot_reset_owner',
    );
    expect(setter.calls, isEmpty);
  });

  test('a failed seat lookup refuses', () async {
    final setter = _Setter();
    final result = await _useCase(setter, fails: true).reset(
      principal: _principal(_owner, PlatformRole.admin),
      targetUserId: _player,
    );

    expect(result, isA<Err<IssuedTemporaryPassword>>());
    expect(setter.calls, isEmpty);
  });

  test('an unknown account is admin.user_not_found', () async {
    final setter = _Setter();
    final result = await _useCase(setter).reset(
      principal: _principal(_owner, PlatformRole.admin),
      targetUserId: _ghost,
    );

    expect(
      (result as Err<IssuedTemporaryPassword>).error.code,
      'admin.user_not_found',
    );
    expect(setter.calls, isEmpty);
  });

  test('a malformed id is refused before anything is set', () async {
    final setter = _Setter();
    final result = await _useCase(setter).reset(
      principal: _principal(_owner, PlatformRole.admin),
      targetUserId: 'not-a-uuid',
    );

    expect(result, isA<Err<IssuedTemporaryPassword>>());
    expect(setter.calls, isEmpty);
  });

  test('a refusal of the provider is returned, with no password', () async {
    final setter = _Setter()
      ..fail = const AppError.transient('admin.password_reset_refused', 'no');
    final result = await _useCase(setter).reset(
      principal: _principal(_owner, PlatformRole.admin),
      targetUserId: _player,
    );

    final error = (result as Err<IssuedTemporaryPassword>).error;
    expect(error.code, 'admin.password_reset_refused');
    expect(error.message, isNot(contains('Abcd2345efgh67')));
  });

  test('a generated password has every kind and no look-alike', () {
    final random = Random(7);
    for (var i = 0; i < 200; i++) {
      final String p = generateTemporaryPassword(random: random);
      expect(p.length, 14);
      expect(p, contains(RegExp(r'[A-Z]')));
      expect(p, contains(RegExp(r'[a-z]')));
      expect(p, contains(RegExp(r'[0-9]')));
      expect(p, isNot(contains(RegExp(r'[0OolI1]'))));
    }
  });
}
