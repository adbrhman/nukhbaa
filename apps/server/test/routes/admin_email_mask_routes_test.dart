import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/admin/duplicate-names/index.dart' as duplicates_route;
// ignore: always_use_package_imports
import '../../routes/admin/new-players/index.dart' as new_players_route;
// ignore: always_use_package_imports
import '../../routes/admin/shared-devices/index.dart' as devices_route;
// ignore: always_use_package_imports
import '../../routes/admin/users/[id]/display-name/index.dart' as rename_route;
// ignore: always_use_package_imports
import '../../routes/admin/users/index.dart' as users_route;
// ignore: always_use_package_imports
import '../../routes/owner/hidden-accounts/index.dart' as hidden_route;
import 'competition_route_harness.dart';

/// The owner seats: [owners].
final class _Seats implements OwnerNotices {
  _Seats(this.owners);

  final Set<UserId> owners;

  @override
  Future<Result<UserId?>> ownerId() async =>
      Result.ok(owners.isEmpty ? null : owners.first);

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(owners.contains(user));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

final class _Devices implements DeviceSightings {
  _Devices(this.groups);

  final List<SharedDeviceGroup> groups;

  @override
  Future<Result<void>> record({
    required String installId,
    required UserId userId,
  }) => throw UnimplementedError();

  @override
  Future<Result<List<SharedDeviceGroup>>> sharedDevices({
    required int limit,
  }) async => Result.ok(groups);
}

final class _Names implements DuplicateNameReader {
  _Names(this.groups);

  final List<DuplicateNameGroup> groups;

  @override
  Future<Result<List<DuplicateNameGroup>>> duplicateNames({
    required int limit,
  }) async => Result.ok(groups);
}

final class _Players implements NewPlayerReader {
  @override
  Future<Result<List<NewPlayer>>> newPlayers({
    required int days,
    required int limit,
  }) async => Result.ok(<NewPlayer>[
    NewPlayer(
      user: storedUser(),
      joinedAt: DateTime.utc(2026, 11, 2, 12),
      phoneAccounts: 1,
      predictions: 0,
      nameHint: null,
    ),
  ]);
}

/// A directory over one stored account.
final class _Directory implements UserDirectory {
  _Directory(this.current);

  User current;

  @override
  Future<Result<User?>> findUser(UserId id) async =>
      Result.ok(id == current.id ? current : null);

  @override
  Future<Result<User>> updateDisplayName(
    UserId userId,
    String displayName,
  ) async {
    current = current.copyWith(displayName: displayName);
    return Result.ok(current);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

final class _Store implements HiddenAccountStore {
  @override
  Future<Result<List<HiddenAccount>>> list() async => Result.ok(<HiddenAccount>[
    HiddenAccount(user: storedUser(), hiddenAt: DateTime.utc(2026, 11, 11, 20)),
  ]);

  @override
  Future<Result<bool>> hide(UserId target) async => const Result.ok(true);

  @override
  Future<Result<bool>> show(UserId target) async => const Result.ok(true);
}

final class _Owner implements OwnerNotices {
  const _Owner();

  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(kAdminId));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(user == const UserId(kAdminId));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

/// R4, decision d5: the six admin routes that carry another account's e-mail
/// answer it masked to an admin with no owner seat and whole to an owner
/// seat; the `/owner` routes keep it whole.
void main() {
  for (final bool seated in <bool>[false, true]) {
    final who = seated ? 'an owner seat' : 'an admin without a seat';
    final shown = seated ? 'target@example.com' : 'ta***@example.com';
    final found = seated ? 1 : 0;

    AdminEmailAccess access() => AdminEmailAccess(
      owners: _Seats(seated ? <UserId>{const UserId(kAdminId)} : <UserId>{}),
    );

    group(who, () {
      test('GET /admin/users shows the address as $shown', () async {
        final users = InMemoryUserAdminRepository()..seed(storedUser());
        final a = access();

        final response = await users_route.onRequest(
          wireContext(
            root: CompositionRoot.forTesting(
              listUsers: ListUsers(users: users, emailAccess: a),
              adminEmailAccess: a,
            ),
            principal: adminPrincipal(),
            method: HttpMethod.get,
          ),
        );

        expect(response.statusCode, HttpStatus.ok);
        final rows = (await decodeBody(response))['users']! as List<Object?>;
        expect(asMap(rows.single)['email'], shown);
      });

      test(
        'GET /admin/users finds $found account by part of the address',
        () async {
          final users = InMemoryUserAdminRepository()..seed(storedUser());
          final a = access();

          final response = await users_route.onRequest(
            wireContext(
              root: CompositionRoot.forTesting(
                listUsers: ListUsers(users: users, emailAccess: a),
                adminEmailAccess: a,
              ),
              principal: adminPrincipal(),
              method: HttpMethod.get,
              queryParameters: {'search': 'target'},
            ),
          );

          final rows = (await decodeBody(response))['users']! as List<Object?>;
          expect(rows, hasLength(found));
        },
      );

      test('GET /admin/shared-devices shows the address as $shown', () async {
        final response = await devices_route.onRequest(
          wireContext(
            root: CompositionRoot.forTesting(
              adminListSharedDevices: AdminListSharedDevices(
                devices: _Devices([
                  SharedDeviceGroup(
                    users: [storedUser()],
                    lastSeen: DateTime.utc(2026, 11, 2, 9),
                  ),
                ]),
              ),
              adminEmailAccess: access(),
            ),
            principal: adminPrincipal(),
            method: HttpMethod.get,
          ),
        );

        final devices =
            (await decodeBody(response))['devices']! as List<Object?>;
        final users = asMap(devices.single)['users']! as List<Object?>;
        expect(asMap(users.single)['email'], shown);
      });

      test('GET /admin/duplicate-names shows the address as $shown', () async {
        final response = await duplicates_route.onRequest(
          wireContext(
            root: CompositionRoot.forTesting(
              adminListDuplicateNames: AdminListDuplicateNames(
                names: _Names([
                  DuplicateNameGroup([storedUser()]),
                ]),
              ),
              adminEmailAccess: access(),
            ),
            principal: adminPrincipal(),
            method: HttpMethod.get,
          ),
        );

        final groups = (await decodeBody(response))['groups']! as List<Object?>;
        final users = asMap(groups.single)['users']! as List<Object?>;
        expect(asMap(users.single)['email'], shown);
      });

      test('GET /admin/new-players shows the address as $shown', () async {
        final response = await new_players_route.onRequest(
          wireContext(
            root: CompositionRoot.forTesting(
              adminListNewPlayers: AdminListNewPlayers(players: _Players()),
              adminEmailAccess: access(),
            ),
            principal: adminPrincipal(),
            method: HttpMethod.get,
          ),
        );

        final players =
            (await decodeBody(response))['players']! as List<Object?>;
        expect(asMap(asMap(players.single)['user'])['email'], shown);
      });

      test('POST display-name answers the address as $shown', () async {
        final directory = _Directory(storedUser());
        final a = access();

        final response = await rename_route.onRequest(
          wireContext(
            root: CompositionRoot.forTesting(
              adminRenameUser: AdminRenameUser(
                userDirectory: directory,
                owners: _Seats(<UserId>{}),
                auditRecorder: AuditRecorder(
                  auditLog: InMemoryAuditLogRepository(),
                  idGenerator: ScriptedIdGenerator([kAuditEntryId]),
                  clock: FixedClock(DateTime.utc(2026, 10, 2, 12)),
                ),
              ),
              adminEmailAccess: a,
            ),
            principal: adminPrincipal(),
            body: {'display_name': 'أحمد الثاني', 'reason': 'اسم مكرر'},
          ),
          kTargetUserId,
        );

        expect(response.statusCode, HttpStatus.ok);
        expect((await decodeBody(response))['email'], shown);
      });
    });
  }

  test(
    'an owner route keeps the address whole whatever the seats say',
    () async {
      final response = await hidden_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(
            ownerHiddenAccounts: OwnerHiddenAccounts(
              store: _Store(),
              owner: const _Owner(),
            ),
          ),
          principal: adminPrincipal(),
          method: HttpMethod.get,
        ),
      );

      expect(response.statusCode, HttpStatus.ok);
      final accounts =
          (await decodeBody(response))['accounts']! as List<Object?>;
      expect(
        asMap(asMap(accounts.single)['user'])['email'],
        'target@example.com',
      );
    },
  );
}

Map<String, Object?> asMap(Object? value) =>
    (value! as Map<Object?, Object?>).cast<String, Object?>();
