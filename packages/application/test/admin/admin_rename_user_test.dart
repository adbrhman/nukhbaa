import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import 'fakes.dart';

/// A directory holding users by id. [taken] names belong to someone else:
/// writing one fails the way the database does (migration 0084).
final class _Directory implements UserDirectory {
  final Map<String, User> byId = {};
  final Set<String> taken = {};
  int writes = 0;

  @override
  Future<Result<User?>> findUser(UserId id) async => Result.ok(byId[id.value]);

  @override
  Future<Result<User?>> replaceDisplayName(
    UserId userId, {
    required String expected,
    required String displayName,
  }) => throw UnimplementedError();

  @override
  Future<Result<User>> updateDisplayName(
    UserId userId,
    String displayName,
  ) async {
    writes++;
    if (taken.contains(displayName)) {
      return const Result.err(
        AppError.validation(
          'identity.display_name_taken',
          'هذا الاسم مستخدم، اختر اسمًا آخر',
        ),
      );
    }
    final current = byId[userId.value]!;
    final next = User(
      id: current.id,
      email: current.email,
      role: current.role,
      status: current.status,
      displayName: displayName,
    );
    byId[userId.value] = next;
    return Result.ok(next);
  }

  @override
  Future<Result<User>> ensureUser(AuthenticatedUser principal) =>
      throw UnimplementedError();

  @override
  Future<Result<void>> updateUtcOffsetMinutes(UserId userId, int minutes) =>
      throw UnimplementedError();

  @override
  Future<Result<User>> setAvatar(UserId userId, List<int> bytes, String mime) =>
      throw UnimplementedError();

  @override
  Future<Result<User>> clearAvatar(UserId userId) => throw UnimplementedError();

  @override
  Future<Result<StoredAvatar?>> readAvatar(UserId userId) =>
      throw UnimplementedError();
}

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

/// A second owner seat (the backup), distinct from the target.
const String _backupUuid = '66666666-6666-4666-8666-666666666666';

void main() {
  late _Directory directory;
  late InMemoryAuditLogRepository auditLog;
  late _Seats seats;
  late AdminRenameUser rename;

  setUp(() {
    directory = _Directory();
    directory.byId[targetUuid] = storedUser(id: targetUuid);
    auditLog = InMemoryAuditLogRepository();
    seats = _Seats(<UserId>{});
    rename = AdminRenameUser(
      userDirectory: directory,
      auditRecorder: auditRecorderOver(auditLog),
      owners: seats,
    );
  });

  final admin = principal(userId: adminUuid);

  test('renames the user, trims the name and audits old and new', () async {
    final result = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: '  أحمد الثاني ',
      reason: 'اسم مكرر',
    );

    expect((result as Ok<User>).value.displayName, 'أحمد الثاني');
    expect(directory.byId[targetUuid]!.displayName, 'أحمد الثاني');
    final entry = auditLog.rows.single;
    expect(entry.action, AuditAction.userRenamed);
    expect(entry.actorId.value, adminUuid);
    expect(entry.targetRef, targetUuid);
    expect(entry.reason, 'اسم مكرر | Human -> أحمد الثاني');
  });

  test(
    'a name another player holds is refused and nothing is audited',
    () async {
      directory.taken.add('خالد');

      final result = await rename(
        principal: admin,
        targetUserId: targetUuid,
        displayName: 'خالد',
        reason: 'اسم مكرر',
      );

      expect((result as Err<User>).error.code, 'identity.display_name_taken');
      expect(directory.byId[targetUuid]!.displayName, 'Human');
      expect(auditLog.rows, isEmpty);
    },
  );

  test('a player cannot rename anyone', () async {
    final result = await rename(
      principal: principal(userId: adminUuid, role: PlatformRole.user),
      targetUserId: targetUuid,
      displayName: 'خالد',
      reason: 'x',
    );

    expect((result as Err<User>).error.code, 'auth.insufficient_role');
    expect(directory.writes, 0);
  });

  test('a blank reason or a blank name is refused before any write', () async {
    final noReason = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: 'خالد',
      reason: '  ',
    );
    final noName = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: ' ',
      reason: 'اسم مكرر',
    );

    expect((noReason as Err<User>).error.code, 'admin.rename_reason_required');
    expect((noName as Err<User>).error.code, 'identity.display_name_empty');
    expect(directory.writes, 0);
    expect(auditLog.rows, isEmpty);
  });

  test('an unknown account is not found', () async {
    final result = await rename(
      principal: admin,
      targetUserId: participantUuid,
      displayName: 'خالد',
      reason: 'اسم مكرر',
    );

    expect((result as Err<User>).error.code, 'admin.user_not_found');
  });

  test('the same name again writes and audits nothing', () async {
    final result = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: 'Human',
      reason: 'اسم مكرر',
    );

    expect((result as Ok<User>).value.displayName, 'Human');
    expect(directory.writes, 0);
    expect(auditLog.rows, isEmpty);
  });

  test('an owner seat holder cannot be renamed', () async {
    seats.owners.add(const UserId(targetUuid));

    final result = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: 'خالد',
      reason: 'اسم مكرر',
    );

    expect((result as Err<User>).error.code, 'admin.cannot_rename_owner');
    expect(directory.byId[targetUuid]!.displayName, 'Human');
    expect(directory.writes, 0);
    expect(auditLog.rows, isEmpty);
  });

  test('a backup owner seat is protected the same way', () async {
    directory.byId[_backupUuid] = storedUser(
      id: _backupUuid,
      role: PlatformRole.admin,
    );
    seats.owners.addAll([const UserId(targetUuid), const UserId(_backupUuid)]);

    final result = await rename(
      principal: admin,
      targetUserId: _backupUuid,
      displayName: 'خالد',
      reason: 'اسم مكرر',
    );

    expect((result as Err<User>).error.code, 'admin.cannot_rename_owner');
    expect(directory.writes, 0);
    expect(auditLog.rows, isEmpty);
  });

  test('an admin without an owner seat is renamed as before', () async {
    directory.byId[targetUuid] = storedUser(
      id: targetUuid,
      role: PlatformRole.admin,
    );
    seats.owners.add(const UserId(_backupUuid));

    final result = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: 'خالد',
      reason: 'اسم مكرر',
    );

    expect((result as Ok<User>).value.displayName, 'خالد');
    expect(directory.writes, 1);
    expect(auditLog.rows.single.action, AuditAction.userRenamed);
  });

  test('an owner cannot rename his own seat account either', () async {
    seats.owners.add(const UserId(targetUuid));

    final result = await rename(
      principal: principal(userId: targetUuid),
      targetUserId: targetUuid,
      displayName: 'خالد',
      reason: 'اسم مكرر',
    );

    expect((result as Err<User>).error.code, 'admin.cannot_rename_owner');
    expect(directory.writes, 0);
  });

  test('the same name on an owner seat holder is refused too', () async {
    seats.owners.add(const UserId(targetUuid));

    final result = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: 'Human',
      reason: 'اسم مكرر',
    );

    expect((result as Err<User>).error.code, 'admin.cannot_rename_owner');
    expect(directory.writes, 0);
    expect(auditLog.rows, isEmpty);
  });

  test('a failed seat lookup refuses with its own error', () async {
    seats.fail = true;

    final result = await rename(
      principal: admin,
      targetUserId: targetUuid,
      displayName: 'خالد',
      reason: 'اسم مكرر',
    );

    expect((result as Err<User>).error.code, 'db.down');
    expect(directory.byId[targetUuid]!.displayName, 'Human');
    expect(directory.writes, 0);
    expect(auditLog.rows, isEmpty);
  });

  test('an unknown account is not found before the seat is read', () async {
    seats.fail = true;

    final result = await rename(
      principal: admin,
      targetUserId: participantUuid,
      displayName: 'خالد',
      reason: 'اسم مكرر',
    );

    expect((result as Err<User>).error.code, 'admin.user_not_found');
  });
}
