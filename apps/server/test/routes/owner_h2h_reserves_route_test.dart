/// `/owner/h2h-reserves` from the route handler and the real use-case over
/// a scripted roster. (The owner gate itself is tested with the other
/// `/owner` routes.)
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
import '../../routes/owner/h2h-reserves/index.dart' as route;
import 'competition_route_harness.dart';

// NK451a
final class _Owners implements OwnerNotices {
  @override
  Future<Result<bool>> isOwner(UserId user) async => const Result.ok(true);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected ${invocation.memberName}');
}

final class _Roster implements H2hReserveRoster {
  final List<String> calls = [];

  @override
  Future<Result<List<H2hReserveEntry>>> listOf(DateTime monthStart) async =>
      const Result.ok([
        H2hReserveEntry(
          userId: UserId(kUserId),
          email: 'a@b.co',
          displayName: 'A',
        ),
      ]);

  @override
  Future<Result<bool>> add({
    required DateTime monthStart,
    required String email,
    required UserId by,
    required String logId,
  }) async {
    calls.add('add $email');
    return const Result.ok(true);
  }

  @override
  Future<Result<bool>> remove({
    required DateTime monthStart,
    required String email,
    required UserId by,
    required String logId,
  }) async {
    calls.add('remove $email');
    return const Result.ok(false);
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
  late _Roster roster;

  setUp(() => roster = _Roster());

  Future<Response> send(HttpMethod method, {Object? body}) => route.onRequest(
    wireContext(
      root: CompositionRoot.forTesting(
        ownerH2hReserves: OwnerH2hReserves(
          roster: roster,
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

  test('GET lists the reserves', () async {
    final body = await decodeBody(await send(HttpMethod.get));
    expect((body['reserves']! as List).single, containsPair('email', 'a@b.co'));
  });

  test('POST adds and DELETE removes by email', () async {
    const body = {'month': '2027-01-01', 'email': 'a@b.co'};
    final added = await send(HttpMethod.post, body: body);
    final removed = await send(HttpMethod.delete, body: body);
    expect((await decodeBody(added))['changed'], true);
    expect((await decodeBody(removed))['changed'], false);
    expect(roster.calls, ['add a@b.co', 'remove a@b.co']);
  });

  test('a PUT is 405', () async {
    final response = await send(HttpMethod.put);
    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}
