import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// ignore: always_use_package_imports
import '../../routes/admin/users/[id]/points/index.dart' as route;
import 'competition_route_harness.dart';

const String _hidden = 'abcdefab-cdef-abcd-efab-cdefabcdefab';

final class _Phones implements OwnerPhoneReader {
  _Phones({this.fails = false});

  final bool fails;

  @override
  Future<Result<Set<UserId>>> accountsOnOwnerPhones() async => fails
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(<UserId>{const UserId(_hidden)});
}

final class _Seats implements OwnerNotices {
  _Seats({required this.seated});

  final bool seated;

  @override
  Future<Result<bool>> isOwner(UserId user) async => Result.ok(seated);

  @override
  Future<Result<UserId?>> ownerId() => throw UnimplementedError();

  @override
  Future<Result<void>> tell({required String title, required String body}) =>
      throw UnimplementedError();
}

ConcealOwnerAccounts _conceal({bool seated = false, bool fails = false}) =>
    ConcealOwnerAccounts(
      phones: _Phones(fails: fails),
      owners: _Seats(seated: seated),
    );

/// NK453b concealment by id: a concealed account is not found by its id.
void main() {
  Future<Response> points({bool fails = false}) => route.onRequest(
    wireContext(
      root: CompositionRoot.forTesting(
        concealOwnerAccounts: _conceal(fails: fails),
      ),
      principal: adminPrincipal(),
      method: HttpMethod.get,
    ),
    _hidden,
  );

  test('another admin does not find a concealed account', () async {
    final response = await points();

    expect(response.statusCode, HttpStatus.conflict);
    expect((await decodeBody(response))['code'], 'admin.user_not_found');
  });

  test('a failed phone read reads nothing', () async {
    final response = await points(fails: true);

    expect(response.statusCode, HttpStatus.serviceUnavailable);
  });

  test('the id is matched whatever its case', () async {
    final result = await _conceal().guardTarget(
      principal: adminPrincipal(),
      targetUserId: _hidden.toUpperCase(),
    );

    expect(result, isA<Err<void>>());
  });

  test('an owner seat, another account and a player pass the guard', () async {
    final owner = await _conceal(
      seated: true,
    ).guardTarget(principal: adminPrincipal(), targetUserId: _hidden);
    final other = await _conceal().guardTarget(
      principal: adminPrincipal(),
      targetUserId: kUserId,
    );
    final player = await _conceal().guardTarget(
      principal: userPrincipal(),
      targetUserId: _hidden,
    );

    expect(owner, isA<Ok<void>>());
    expect(other, isA<Ok<void>>());
    expect(player, isA<Ok<void>>());
  });
}
