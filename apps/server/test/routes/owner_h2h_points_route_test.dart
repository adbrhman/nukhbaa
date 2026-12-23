// NK451b
/// `/owner/h2h-points` from the route handler and the real use-case over a
/// scripted store.
library;

import 'dart:io';

import 'package:application/application.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`).
// ignore: always_use_package_imports
import '../../routes/owner/h2h-points/index.dart' as route;
import 'competition_route_harness.dart';

final class _Owners implements OwnerNotices {
  @override
  Future<Result<bool>> isOwner(UserId user) async => const Result.ok(true);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

final class _Store implements H2hOwnerPointsStore {
  int added = 0;

  @override
  Future<Result<List<H2hMovedPlayer>>> movedOf(DateTime monthStart) async =>
      const Result.ok([
        H2hMovedPlayer(
          userId: UserId(kUserId),
          email: 'a@b.co',
          displayName: 'A',
        ),
      ]);

  @override
  Future<Result<List<H2hOwnerPointsEntry>>> entriesOf(
    DateTime monthStart,
  ) async => const Result.ok(<H2hOwnerPointsEntry>[]);

  @override
  Future<Result<void>> add({
    required String id,
    required String logId,
    required DateTime monthStart,
    required UserId userId,
    required int points,
    required String reason,
    required UserId by,
  }) async {
    added += points;
    return const Result.ok(null);
  }
}

final class _Ids implements IdGenerator {
  @override
  String newUuid() => kUserId;
}

const _owner = AuthenticatedUser(
  userId: UserId(kUserId),
  role: PlatformRole.admin,
);

void main() {
  late _Store store;

  setUp(() => store = _Store());

  Future<Response> send(HttpMethod method, {Object? body}) => route.onRequest(
    wireContext(
      root: CompositionRoot.forTesting(
        ownerH2hPoints: OwnerH2hPoints(
          store: store,
          owner: _Owners(),
          idGenerator: _Ids(),
        ),
      ),
      principal: _owner,
      method: method,
      body: body,
      queryParameters: const {'month': '2027-01-01'},
    ),
  );

  test('GET lists the moved players', () async {
    final body = await decodeBody(await send(HttpMethod.get));
    expect((body['players']! as List).single, containsPair('email', 'a@b.co'));
    expect(body['entries'], isEmpty);
  });

  test('POST adds the points', () async {
    final response = await send(
      HttpMethod.post,
      body: const {
        'month': '2027-01-01',
        'user_id': kUserId,
        'points': 3,
        'reason': 'why',
      },
    );
    expect((await decodeBody(response))['added'], true);
    expect(store.added, 3);
  });

  test('a PUT is 405', () async {
    final response = await send(HttpMethod.put);
    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}
