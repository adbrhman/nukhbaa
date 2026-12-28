import 'dart:io';

import 'package:application/application.dart';
import 'package:server/composition/composition_root.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/admin/result-exceptions/index.dart' as route;
import 'competition_route_harness.dart';

const String _fixture = '00000000-0156-4000-8000-0000000000f1';

CompositionRoot _root() {
  final board = ResultExceptionBoard()
    ..put(
      ResultException(
        fixtureId: _fixture,
        reason: ResultExceptionReason.postponed,
        kickoffAt: DateTime.utc(2026, 12, 20, 15),
      ),
    );
  return CompositionRoot.forTesting(
    listResultExceptions: ListResultExceptions(board: board),
  );
}

/// `GET /admin/result-exceptions` (rdm03b).
void main() {
  test('an admin gets each match and why', () async {
    final response = await route.onRequest(
      wireContext(
        root: _root(),
        principal: adminPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.ok);
    expect((await decodeBody(response))['items'], [
      {
        'fixture_id': _fixture,
        'reason': 'postponed',
        'kickoff_at': '2026-12-20T15:00:00.000Z',
      },
    ]);
  });

  test('a player is refused', () async {
    final response = await route.onRequest(
      wireContext(
        root: _root(),
        principal: userPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.unauthorized);
  });
}
