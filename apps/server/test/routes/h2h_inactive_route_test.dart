/// NK388 (owner, 2026-11-30): `GET /admin/h2h/inactive` from the real
/// handler and the real `ListH2hInactive`: the group of the absent and the
/// registered who never predicted on the wire, and a player refused before
/// anything is read. The SQL is tested in
/// supabase/tests/0229_h2h_late_seats_test.sql.
library;

import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/admin/h2h/inactive/index.dart' as inactive_route;
import 'competition_route_harness.dart';

final _now = DateTime.utc(2026, 12, 9, 12);

final class _Reader implements H2hInactiveReader {
  DateTime? readAt;

  @override
  Future<Result<List<H2hInactivePlayer>>> inactiveAt(DateTime now) async {
    readAt = now;
    return const Result.ok([
      H2hInactivePlayer(
        userId: UserId('00000000-0000-4000-9000-000000000001'),
        displayName: 'سالم',
        kind: H2hInactiveKind.absent,
        days: 4,
      ),
      H2hInactivePlayer(
        userId: UserId('00000000-0000-4000-9000-000000000002'),
        displayName: null,
        kind: H2hInactiveKind.neverPredicted,
        days: 61,
      ),
    ]);
  }
}

final class _At implements Clock {
  @override
  DateTime nowUtc() => _now;
}

void main() {
  test(
    'the admin reads the group, the absent first, with their days',
    () async {
      final reader = _Reader();
      final response = await inactive_route.onRequest(
        wireContext(
          root: CompositionRoot.forTesting(
            listH2hInactive: ListH2hInactive(reader: reader, clock: _At()),
          ),
          principal: adminPrincipal(),
          method: HttpMethod.get,
        ),
      );

      expect(response.statusCode, HttpStatus.ok);
      final body = await decodeBody(response);
      expect(body['players'], [
        {
          'user_id': '00000000-0000-4000-9000-000000000001',
          'display_name': 'سالم',
          'kind': 'absent',
          'days': 4,
        },
        {
          'user_id': '00000000-0000-4000-9000-000000000002',
          'display_name': null,
          'kind': 'never_predicted',
          'days': 61,
        },
      ]);
      expect(reader.readAt, _now);
    },
  );

  test('a player is refused before anything is read', () async {
    final reader = _Reader();
    final response = await inactive_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(
          listH2hInactive: ListH2hInactive(reader: reader, clock: _At()),
        ),
        principal: userPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.unauthorized);
    expect(reader.readAt, isNull);
  });
}
