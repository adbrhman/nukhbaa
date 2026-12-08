import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/admin/error-releases/index.dart' as route;
import 'competition_route_harness.dart';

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

final class _Reader implements ErrorReleaseReader {
  int reads = 0;

  @override
  Future<Result<List<ErrorReleaseSummary>>> releases({
    required int limit,
  }) async {
    reads++;
    return Result.ok([
      ErrorReleaseSummary(
        build: 'abc1235',
        errors: 3,
        critical: 1,
        occurrences: 120,
        firstSeenAt: DateTime.utc(2026, 10, 3, 9),
        lastSeenAt: DateTime.utc(2026, 10, 3, 10),
      ),
    ]);
  }

  @override
  Future<Result<List<ErrorFileSummary>>> files({required int limit}) async =>
      const Result.ok([
        ErrorFileSummary(
          file: 'package:mobile/features/fixtures/card.dart',
          errors: 2,
          occurrences: 90,
        ),
      ]);
}

void main() {
  late _Reader reader;
  late _Seats seats;
  late CompositionRoot root;

  setUp(() {
    reader = _Reader();
    seats = _Seats(<UserId>{const UserId(kAdminId)});
    root = CompositionRoot.forTesting(
      adminErrorReleases: AdminErrorReleases(reader: reader, owners: seats),
    );
  });

  test('GET /admin/error-releases answers builds and files', () async {
    final response = await route.onRequest(
      wireContext(
        root: root,
        principal: adminPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    final release =
        (body['releases']! as List<Object?>).single! as Map<String, Object?>;
    expect(release['build'], 'abc1235');
    expect(release['critical'], 1);
    final file =
        (body['files']! as List<Object?>).single! as Map<String, Object?>;
    expect(file['occurrences'], 90);
  });

  test('an admin without an owner seat gets two empty lists', () async {
    seats.owners.clear();

    final response = await route.onRequest(
      wireContext(
        root: root,
        principal: adminPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.ok);
    final body = await decodeBody(response);
    expect(body['releases'], isEmpty);
    expect(body['files'], isEmpty);
    expect(reader.reads, 0);
  });

  test('a failed seat lookup counts as no seat', () async {
    seats.fail = true;

    final response = await route.onRequest(
      wireContext(
        root: root,
        principal: adminPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect((await decodeBody(response))['releases'], isEmpty);
    expect(reader.reads, 0);
  });

  test('a player is refused', () async {
    final response = await route.onRequest(
      wireContext(
        root: root,
        principal: userPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.unauthorized);
  });
}
