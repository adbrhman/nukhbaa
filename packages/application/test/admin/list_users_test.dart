import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart';

/// The owner seats: [owners], or a failed lookup when [fail].
final class _Seats implements OwnerNotices {
  _Seats(this.owners);

  final Set<UserId> owners;
  bool fail = false;

  @override
  Future<Result<UserId?>> ownerId() async =>
      Result.ok(owners.isEmpty ? null : owners.first);

  @override
  Future<Result<bool>> isOwner(UserId user) async => fail
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(owners.contains(user));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

/// The ids [ListUsers] finds for [search], called by the admin [adminUuid]:
/// who holds an owner seat when [seated], and the seat lookup fails when
/// [fail]. Two accounts exist: Ahmed (e-mail `Ahmed.Ali@example.com`) and
/// Salem.
Future<List<String>> _found(
  String? search, {
  bool seated = false,
  bool fail = false,
}) async {
  final seats = _Seats(seated ? <UserId>{const UserId(adminUuid)} : <UserId>{})
    ..fail = fail;
  final users = InMemoryUserAdminRepository()
    ..seed(
      storedUser(
        id: targetUuid,
        email: 'Ahmed.Ali@example.com',
      ).copyWith(displayName: 'علي'),
    )
    ..seed(
      storedUser(
        id: participantUuid,
        email: 'other@example.com',
      ).copyWith(displayName: 'سالم'),
    );
  final useCase = ListUsers(
    users: users,
    emailAccess: AdminEmailAccess(owners: seats),
  );

  final result = await useCase(
    principal: principal(userId: adminUuid),
    search: search,
  );

  return (result as Ok<List<User>>).value.map((u) => u.id.value).toList();
}

void main() {
  const adminId = adminUuid;
  const targetId = targetUuid;

  test('search matches display name as well as email', () async {
    final users = InMemoryUserAdminRepository();
    users.seed(
      storedUser(
        id: targetId,
        email: 'email@example.com',
      ).copyWith(displayName: 'علي المغربي'),
    );
    final useCase = ListUsers(
      users: users,
      emailAccess: const AdminEmailAccess.alwaysMasked(),
    );

    final result = await useCase(
      principal: principal(userId: adminId),
      search: 'المغربي',
    );

    expect(result, isA<Ok<List<User>>>());
    expect((result as Ok<List<User>>).value.single.displayName, 'علي المغربي');
  });

  test('an owner seat finds an account by a part of its e-mail', () async {
    expect(await _found('ahmed.ali', seated: true), [targetUuid]);
  });

  test('an admin without a seat needs the whole address', () async {
    expect(await _found('ahmed.ali'), isEmpty);
    expect(await _found('ahmed.ali@exam'), isEmpty);
    expect(await _found('AHMED.ALI@EXAMPLE.COM'), [targetUuid]);
  });

  test('the display name is still found by a part, seat or not', () async {
    expect(await _found('عل'), [targetUuid]);
    expect(await _found('عل', seated: true), [targetUuid]);
  });

  test('a failed seat lookup searches the whole address only', () async {
    expect(await _found('ahmed', seated: true, fail: true), isEmpty);
    expect(await _found('ahmed.ali@example.com', seated: true, fail: true), [
      targetUuid,
    ]);
  });

  test('a blank search browses everyone, seat or not', () async {
    expect(await _found('   '), hasLength(2));
    expect(await _found('   ', seated: true), hasLength(2));
  });
}
