import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// ignore: always_use_package_imports
import '../../routes/admin/shared-devices/index.dart' as route;
import 'competition_route_harness.dart';

final class _Devices implements DeviceSightings {
  @override
  Future<Result<void>> record({
    required String installId,
    required UserId userId,
  }) => throw UnimplementedError();

  @override
  Future<Result<List<SharedDeviceGroup>>> sharedDevices({
    required int limit,
  }) async => Result.ok([
    SharedDeviceGroup(
      users: [
        storedUser(),
        storedUser(id: kUserId),
      ],
      lastSeen: DateTime.utc(2026, 12, 24),
    ),
  ]);
}

final class _Phones implements OwnerPhoneReader {
  _Phones({this.fails = false});

  final bool fails;

  @override
  Future<Result<Set<UserId>>> accountsOnOwnerPhones() async => fails
      ? const Result.err(AppError.transient('db.down', 'down'))
      : Result.ok(<UserId>{const UserId(kUserId)});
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

/// NK453a concealment: the owner's accounts are not listed to other admins.
void main() {
  Future<Response> list({required bool seated, bool fails = false}) =>
      route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(
            adminListSharedDevices: AdminListSharedDevices(devices: _Devices()),
            concealOwnerAccounts: ConcealOwnerAccounts(
              phones: _Phones(fails: fails),
              owners: _Seats(seated: seated),
            ),
          ),
          principal: adminPrincipal(),
          method: HttpMethod.get,
        ),
      );

  test('an owner seat sees every account', () async {
    final body = await decodeBody(await list(seated: true));

    final phone = (body['devices']! as List<Object?>).single! as Map;
    expect(phone['users']! as List<Object?>, hasLength(2));
  });

  test('another admin does not see the concealed account', () async {
    final body = await decodeBody(await list(seated: false));

    expect(body['devices'], isEmpty);
  });

  test('a failed phone read serves no list', () async {
    final response = await list(seated: false, fails: true);

    expect(response.statusCode, HttpStatus.serviceUnavailable);
  });
}
