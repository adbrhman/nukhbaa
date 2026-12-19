import 'dart:io';
import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:excel/excel.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/player_export_generator.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`);
// a relative import is the documented way to unit-test the handler.
// ignore: always_use_package_imports
import '../../routes/admin/participants/[id]/export/index.dart' as route;
import 'competition_route_harness.dart';

/// `GET /admin/participants/{id}/export` (NK429) from the real handler:
/// the owner gate, the 400s and the 405, the xlsx opens as a workbook
/// with its summary sheet, and the audit row is written. The PDF's own
/// Arabic shaping is the generator's test; this proves the route.
void main() {
  final owner = adminPrincipal();

  ({CompositionRoot root, InMemoryAuditLogRepository audit}) setup({
    bool seatAdminAsOwner = true,
  }) {
    final audit = InMemoryAuditLogRepository();
    final root = CompositionRoot.forTesting(
      exportPlayerDetails: ExportPlayerDetails(
        users: _Users(),
        source: _Source(),
        owners: _Seats(seatAdminAsOwner),
        auditRecorder: AuditRecorder(
          auditLog: audit,
          idGenerator: ScriptedIdGenerator([kAuditEntryId]),
          clock: FixedClock(DateTime.utc(2026, 12, 18)),
        ),
      ),
      exportFonts: const PlayerExportFonts.empty(),
    );
    return (root: root, audit: audit);
  }

  test('the owner reads an xlsx with its summary sheet, audited', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.get,
        queryParameters: const {'scope': 'all', 'format': 'xlsx'},
      ),
      kUserId,
    );

    expect(response.statusCode, HttpStatus.ok);
    final disposition = response.headers['content-disposition'] ?? '';
    expect(disposition, contains('nukhbaa-player-88888888-all-'));
    expect(disposition, endsWith('.xlsx"'));
    final bytes = await response.bytes().fold<List<int>>(
      <int>[],
      (all, chunk) => all..addAll(chunk),
    );
    final excel = Excel.decodeBytes(bytes);
    expect(excel.tables.keys, contains('ملخص'));
    expect(s.audit.entries.single.action, AuditAction.playerExportGenerated);
    expect(s.audit.entries.single.reason, 'scope=all, format=xlsx');
  });

  test('another admin is refused 409 owner_only, nothing served', () async {
    final s = setup(seatAdminAsOwner: false);
    final otherAdmin = const AuthenticatedUser(
      userId: UserId('99999999-9999-4999-8999-999999999999'),
      role: PlatformRole.admin,
    );
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: otherAdmin,
        method: HttpMethod.get,
        queryParameters: const {'scope': 'all', 'format': 'xlsx'},
      ),
      kUserId,
    );

    expect(response.statusCode, HttpStatus.conflict);
    expect(s.audit.entries, isEmpty);
  });

  test('a player is refused 401', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: userPrincipal(),
        method: HttpMethod.get,
        queryParameters: const {'scope': 'all', 'format': 'xlsx'},
      ),
      kUserId,
    );

    expect(response.statusCode, HttpStatus.unauthorized);
  });

  test('no scope or format is 400', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(root: s.root, principal: owner, method: HttpMethod.get),
      kUserId,
    );

    expect(response.statusCode, HttpStatus.badRequest);
  });

  test('a bad month is 400; a good month is audited and named', () async {
    final s = setup();
    final bad = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.get,
        queryParameters: const {
          'scope': 'h2h',
          'format': 'xlsx',
          'month': '2026-13',
        },
      ),
      kUserId,
    );
    expect(bad.statusCode, HttpStatus.badRequest);
    expect(s.audit.entries, isEmpty);

    final good = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.get,
        queryParameters: const {
          'scope': 'h2h',
          'format': 'xlsx',
          'month': '2026-12',
        },
      ),
      kUserId,
    );
    expect(good.statusCode, HttpStatus.ok);
    expect(
      good.headers['content-disposition'] ?? '',
      contains('-h2h-2026-12-'),
    );
    expect(
      s.audit.entries.single.reason,
      'scope=h2h, format=xlsx, month=2026-12',
    );
  });

  test('a non-GET is 405', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.post,
        queryParameters: const {'scope': 'all', 'format': 'xlsx'},
      ),
      kUserId,
    );

    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });

  test('a PDF without the fonts is refused 503, Excel still works', () async {
    final s = setup();
    final response = await route.onRequest(
      wireContext(
        root: s.root,
        principal: owner,
        method: HttpMethod.get,
        queryParameters: const {'scope': 'all', 'format': 'pdf'},
      ),
      kUserId,
    );

    expect(response.statusCode, HttpStatus.serviceUnavailable);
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
  const _Seats(this.adminIsOwner);

  final bool adminIsOwner;

  @override
  Future<Result<UserId?>> ownerId() async => Result.ok(const UserId(kAdminId));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(adminIsOwner && user.value == kAdminId);

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}
