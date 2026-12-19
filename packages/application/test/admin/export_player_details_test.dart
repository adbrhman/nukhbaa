import 'package:application/application.dart';
import 'package:application/src/admin/ports/player_export_source.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../support/fakes.dart';

/// The owner's one-player export use-case (NK429): the gate, the 400s,
/// the not-found, and the audit written BEFORE the data is served.
void main() {
  const owner = UserId('11111111-1111-4111-8111-000000000001');
  const otherAdmin = UserId('22222222-2222-4222-8222-000000000002');
  const player = UserId('88888888-8888-4888-8888-888888888888');

  ({ExportPlayerDetails useCase, InMemoryAuditLog audit}) build({
    bool sourceReads = true,
  }) {
    final audit = InMemoryAuditLog();
    return (
      useCase: ExportPlayerDetails(
        users: _Users(player),
        source: _Source(reads: sourceReads),
        owners: _Seats(owner),
        auditRecorder: AuditRecorder(
          auditLog: audit,
          idGenerator: FixedIds('c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2'),
          clock: FixedClock(DateTime.utc(2026, 12, 18)),
        ),
      ),
      audit: audit,
    );
  }

  test('the owner reads one player, audited before served', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: player.value,
      scope: 'all',
      format: 'xlsx',
    );
    expect(result, isA<Ok<(PlayerExportData, bool)>>());
    expect(setup.audit.entries, hasLength(1));
    expect(
      setup.audit.entries.single.action,
      AuditAction.playerExportGenerated,
    );
    expect(setup.audit.entries.single.reason, 'scope=all, format=xlsx');
  });

  test('another admin is refused owner_only and nothing is read', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(
        userId: otherAdmin,
        role: PlatformRole.admin,
      ),
      userId: player.value,
      scope: 'all',
      format: 'xlsx',
    );
    expect(result, isA<Err<(PlayerExportData, bool)>>());
    expect(
      (result as Err<(PlayerExportData, bool)>).error.code,
      'admin.owner_only',
    );
    expect(setup.audit.entries, isEmpty);
  });

  test('a player (not an admin) is refused 401', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: player, role: PlatformRole.user),
      userId: player.value,
      scope: 'all',
      format: 'xlsx',
    );
    expect(
      (result as Err<(PlayerExportData, bool)>).error.kind,
      ErrorKind.authorization,
    );
  });

  test('a bad scope is 400', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: player.value,
      scope: 'nope',
      format: 'xlsx',
    );
    expect(
      (result as Err<(PlayerExportData, bool)>).error.code,
      'admin.export_scope_unknown',
    );
  });

  test('a bad format is 400', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: player.value,
      scope: 'all',
      format: 'csv',
    );
    expect(
      (result as Err<(PlayerExportData, bool)>).error.code,
      'admin.export_format_unknown',
    );
  });

  test('an unknown player is participant_not_found', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: '99999999-9999-4999-8999-999999999999',
      scope: 'all',
      format: 'xlsx',
    );
    expect(
      (result as Err<(PlayerExportData, bool)>).error.code,
      'admin.participant_not_found',
    );
  });

  test('a failed audit write refuses the read', () async {
    final setup = build();
    setup.audit.failNextWith(
      const AppError.transient('audit.down', 'The trail is down'),
    );
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: player.value,
      scope: 'all',
      format: 'xlsx',
    );
    expect((result as Err<(PlayerExportData, bool)>).error.code, 'audit.down');
  });
}

final class _Users implements UserAdminRepository {
  const _Users(this.known);

  final UserId known;

  @override
  Future<Result<User?>> findUserById(UserId id) async => Result.ok(
    id == known
        ? User(
            id: id,
            email: null,
            role: PlatformRole.user,
            status: UserStatus.active,
            displayName: 'علي',
          )
        : null,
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
  _Source({required this.reads});

  final bool reads;
  var asked = false;

  @override
  Future<Result<(PlayerExportData, bool)>> read({
    required UserId user,
    required bool h2h,
    required bool monthly,
    required bool friends,
    DateTime? month,
  }) async {
    asked = true;
    if (!reads) {
      return const Result.err(
        AppError.transient('admin.export_unavailable', 'Down'),
      );
    }
    return const Result.ok((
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
}

final class _Seats implements OwnerNotices {
  const _Seats(this.owner);

  final UserId owner;

  @override
  Future<Result<UserId?>> ownerId() async => Result.ok(owner);

  @override
  Future<Result<bool>> isOwner(UserId user) async => Result.ok(user == owner);

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}
