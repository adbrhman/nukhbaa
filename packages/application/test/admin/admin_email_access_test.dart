import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart';

/// The owner seats: [owners], or a failed lookup when [fail]. [asked] keeps
/// every account that was looked up.
final class _Seats implements OwnerNotices {
  _Seats(this.owners);

  final Set<UserId> owners;
  final List<UserId> asked = <UserId>[];
  bool fail = false;

  @override
  Future<Result<UserId?>> ownerId() async =>
      Result.ok(owners.isEmpty ? null : owners.first);

  @override
  Future<Result<bool>> isOwner(UserId user) async {
    asked.add(user);
    return fail
        ? const Result.err(AppError.transient('db.down', 'down'))
        : Result.ok(owners.contains(user));
  }

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

/// A second owner seat (the backup).
const String _backupUuid = '66666666-6666-4666-8666-666666666666';

void main() {
  late _Seats seats;
  late AdminEmailAccess access;

  setUp(() {
    seats = _Seats(<UserId>{});
    access = AdminEmailAccess(owners: seats);
  });

  test('an owner seat reads in full', () async {
    seats.owners.add(const UserId(adminUuid));

    expect(await access.mayReadFull(principal(userId: adminUuid)), isTrue);
  });

  test('a backup owner seat reads in full', () async {
    seats.owners
      ..add(const UserId(targetUuid))
      ..add(const UserId(_backupUuid));

    expect(await access.mayReadFull(principal(userId: _backupUuid)), isTrue);
  });

  test('an admin without a seat is masked', () async {
    seats.owners.add(const UserId(targetUuid));

    expect(await access.mayReadFull(principal(userId: adminUuid)), isFalse);
  });

  test('a failed seat lookup means masked', () async {
    seats.owners.add(const UserId(adminUuid));
    seats.fail = true;

    expect(await access.mayReadFull(principal(userId: adminUuid)), isFalse);
  });

  test('only the caller is looked up', () async {
    await access.mayReadFull(principal(userId: adminUuid));

    expect(seats.asked, <UserId>[const UserId(adminUuid)]);
  });

  test('an access with no seats masks for everyone', () async {
    const none = AdminEmailAccess.alwaysMasked();

    expect(await none.mayReadFull(principal(userId: adminUuid)), isFalse);
  });
}
