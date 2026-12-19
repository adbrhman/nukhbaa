import 'package:application/application.dart';
import 'package:application/src/admin/ports/player_export_source.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../support/fakes.dart';

/// The export by season-participant id (NK430): the owner gate runs
/// first, only then the id is resolved to the account, and the audit
/// names the ACCOUNT.
void main() {
  const owner = UserId('11111111-1111-4111-8111-000000000001');
  const otherAdmin = UserId('22222222-2222-4222-8222-000000000002');
  const player = UserId('88888888-8888-4888-8888-888888888888');
  const participant = '55555555-5555-4555-8555-555555555555';

  ({
    ExportPlayerDetails useCase,
    InMemoryAuditLog audit,
    _Source source,
    _Resolver resolver,
  })
  build({bool wired = true}) {
    final audit = InMemoryAuditLog();
    final source = _Source();
    final resolver = _Resolver(participant: participant, account: player);
    return (
      useCase: ExportPlayerDetails(
        users: _Users(player),
        source: source,
        owners: _Seats(owner),
        participantUser: wired ? resolver.call : null,
        auditRecorder: AuditRecorder(
          auditLog: audit,
          idGenerator: FixedIds('c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2'),
          clock: FixedClock(DateTime.utc(2026, 12, 19)),
        ),
      ),
      audit: audit,
      source: source,
      resolver: resolver,
    );
  }

  test('the owner exports by participant id, audited on the account', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: participant,
      scope: 'all',
      format: 'xlsx',
      byParticipant: true,
    );
    expect(result, isA<Ok<(PlayerExportData, bool)>>());
    expect(setup.source.lastUser, player);
    expect(setup.audit.entries.single.targetRef, player.value);
    expect(setup.audit.entries.single.reason, 'scope=all, format=xlsx');
  });

  test('another admin is refused owner_only before any lookup', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(
        userId: otherAdmin,
        role: PlatformRole.admin,
      ),
      userId: participant,
      scope: 'all',
      format: 'xlsx',
      byParticipant: true,
    );
    expect(
      (result as Err<(PlayerExportData, bool)>).error.code,
      'admin.owner_only',
    );
    expect(setup.resolver.calls, 0);
    expect(setup.audit.entries, isEmpty);
  });

  test(
    'an unknown participant is participant_not_found, nothing read',
    () async {
      final setup = build();
      final result = await setup.useCase(
        principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
        userId: '99999999-9999-4999-8999-999999999999',
        scope: 'all',
        format: 'xlsx',
        byParticipant: true,
      );
      expect(
        (result as Err<(PlayerExportData, bool)>).error.code,
        'admin.participant_not_found',
      );
      expect(setup.source.lastUser, isNull);
      expect(setup.audit.entries, isEmpty);
    },
  );

  test('a use-case without the resolver refuses a participant id', () async {
    final setup = build(wired: false);
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: participant,
      scope: 'all',
      format: 'xlsx',
      byParticipant: true,
    );
    expect(
      (result as Err<(PlayerExportData, bool)>).error.code,
      'admin.export_participant_unsupported',
    );
  });

  test('an export by account id never asks the resolver', () async {
    final setup = build();
    final result = await setup.useCase(
      principal: AuthenticatedUser(userId: owner, role: PlatformRole.admin),
      userId: player.value,
      scope: 'all',
      format: 'xlsx',
    );
    expect(result, isA<Ok<(PlayerExportData, bool)>>());
    expect(setup.resolver.calls, 0);
  });
}

final class _Resolver {
  _Resolver({required this.participant, required this.account});

  final String participant;
  final UserId account;
  var calls = 0;

  Future<Result<UserId?>> call(String id) async {
    calls++;
    return Result<UserId?>.ok(id == participant ? account : null);
  }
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
  UserId? lastUser;

  @override
  Future<Result<(PlayerExportData, bool)>> read({
    required UserId user,
    required bool h2h,
    required bool monthly,
    required bool friends,
    DateTime? month,
  }) async {
    lastUser = user;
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
