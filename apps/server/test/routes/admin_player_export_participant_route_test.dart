import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`);
// a relative import is the documented way to unit-test the handler.
// ignore: always_use_package_imports
import '../../routes/admin/participants/[id]/export/index.dart' as route;
import 'competition_route_harness.dart';

/// `GET /admin/participants/{id}/export?id_kind=participant` (NK430): the
/// path id is a season-participant id, resolved to the account after the
/// owner gate; a bad `id_kind` is 400; the audit names the account.
void main() {
  const participantId = '55555555-5555-4555-8555-555555555555';
  final owner = adminPrincipal();

  ({CompositionRoot root, InMemoryAuditLogRepository audit}) setup() {
    final audit = InMemoryAuditLogRepository();
    final root = CompositionRoot.forTesting(
      exportPlayerDetails: ExportPlayerDetails(
        users: _Users(),
        source: _Source(),
        owners: _Seats(),
        participantUser: (String id) async => Result<UserId?>.ok(
          id == participantId ? const UserId(kUserId) : null,
        ),
        auditRecorder: AuditRecorder(
          auditLog: audit,
          idGenerator: ScriptedIdGenerator([kAuditEntryId]),
          clock: FixedClock(DateTime.utc(2026, 12, 19)),
        ),
      ),
      exportFonts: const PlayerExportFonts.empty(),
    );
    return (root: root, audit: audit);
  }

  test(
    'a participant id is resolved and the audit names the account',
    () async {
      final s = setup();
      final response = await route.onRequest(
        wireContext(
          root: s.root,
          principal: owner,
          method: HttpMethod.get,
          queryParameters: const {
            'scope': 'all',
            'format': 'xlsx',
            'id_kind': 'participant',
          },
        ),
        participantId,
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(s.audit.entries.single.targetRef, kUserId);
    },
  );

  test('an unknown participant id is 409, nothing audited', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.get,
        queryParameters: const {
          'scope': 'all',
          'format': 'xlsx',
          'id_kind': 'participant',
        },
      ),
      '99999999-9999-4999-8999-999999999999',
    );

    expect(response.statusCode, HttpStatus.conflict);
    expect(s.audit.entries, isEmpty);
  });

  test('an unknown id_kind is 400', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.get,
        queryParameters: const {
          'scope': 'all',
          'format': 'xlsx',
          'id_kind': 'nope',
        },
      ),
      participantId,
    );

    expect(response.statusCode, HttpStatus.badRequest);
  });

  test('id_kind=user keeps the account id path', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.get,
        queryParameters: const {
          'scope': 'all',
          'format': 'xlsx',
          'id_kind': 'user',
        },
      ),
      kUserId,
    );

    expect(response.statusCode, HttpStatus.ok);
  });
}

final class _Users implements UserAdminRepository {
  @override
  Future<Result<User?>> findUserById(UserId id) async => Result.ok(
    User(
      id: id,
      email: null,
      role: PlatformRole.user,
      status: UserStatus.active,
      displayName: 'علي',
    ),
  );

  @override
  Future<Result<User>> updateUser(User user) async => Result.ok(user);

  @override
  Future<Result<List<User>>> listUsers({
    String? search,
    required bool exactEmail,
    required int limit,
  }) async => const Result.ok(<User>[]);

  @override
  Future<Result<UserCounts>> countUsers() async =>
      const Result.ok(UserCounts(total: 0, active: 0, suspended: 0));
}

final class _Source implements PlayerExportSource {
  @override
  Future<Result<(PlayerExportData, bool)>> read({
    required UserId user,
    required bool h2h,
    required bool monthly,
    required bool friends,
    DateTime? month,
  }) async => const Result.ok((
    PlayerExportData(
      shortId: '88888888',
      displayName: 'علي',
      h2hMonths: <H2hExportMonth>[],
      monthlyMonths: <MonthlyExportMonth>[],
      rooms: <FriendsExportRoom>[],
    ),
    false,
  ));
}

final class _Seats implements OwnerNotices {
  @override
  Future<Result<UserId?>> ownerId() async => Result.ok(const UserId(kAdminId));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(user.value == kAdminId);

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}
