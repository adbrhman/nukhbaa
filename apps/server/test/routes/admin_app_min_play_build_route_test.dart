import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/admin/app/min-play-build/index.dart' as route;
import 'competition_route_harness.dart';

/// The owner seats: the harness admin when [seated], nobody otherwise.
final class _Seats implements OwnerNotices {
  const _Seats({required this.seated});

  final bool seated;

  @override
  Future<Result<UserId?>> ownerId() async => const Result.ok(UserId(kAdminId));

  @override
  Future<Result<bool>> isOwner(UserId user) async =>
      Result.ok(seated && user == const UserId(kAdminId));

  @override
  Future<Result<void>> tell({
    required String title,
    required String body,
  }) async => const Result.ok(null);
}

/// The Play minimum the route changes, and the record of each change.
final class _Changes implements PlayMinBuildChangeStore {
  int? minimum;
  bool fail = false;
  final List<({int? build, UserId by, String reason})> calls =
      <({int? build, UserId by, String reason})>[];

  @override
  Future<Result<int?>> change({
    required int? buildNumber,
    required UserId by,
    required String reason,
  }) async {
    if (fail) {
      return const Result.err(AppError.transient('db.down', 'down'));
    }
    calls.add((build: buildNumber, by: by, reason: reason));
    minimum = buildNumber;
    return Result.ok(buildNumber);
  }
}

// NKSEC02D2_04
CompositionRoot _root(_Changes changes, {required bool seated}) =>
    CompositionRoot.forTesting(
      setMinSupportedPlayBuild: SetMinSupportedPlayBuild(
        changes: changes,
        owners: _Seats(seated: seated),
      ),
    );

Future<Response> _put(
  _Changes changes,
  Object? body, {
  bool admin = true,
  bool seated = true,
}) => route.onRequest(
  wireContext(
    root: _root(changes, seated: seated),
    principal: admin ? adminPrincipal() : userPrincipal(),
    method: HttpMethod.put,
    body: body,
  ),
);

/// `PUT /admin/app/min-play-build` (script 253, migration 0206; owner-only
/// with a reason, migration 0234).
void main() {
  test('an owner stores the Play minimum he typed, with the reason', () async {
    final _Changes changes = _Changes();
    final response = await _put(changes, const {
      'build_number': 845,
      'reason': 'a bad release',
    });

    expect(response.statusCode, HttpStatus.ok);
    expect((await decodeBody(response))['min_supported_play_build'], 845);
    expect(changes.minimum, 845);
    expect(changes.calls.single.by, const UserId(kAdminId));
    expect(changes.calls.single.reason, 'a bad release');
  });

  test('and clears it with null', () async {
    final _Changes changes = _Changes()..minimum = 845;
    final response = await _put(changes, const {
      'build_number': null,
      'reason': 'lifted',
    });

    expect(response.statusCode, HttpStatus.ok);
    expect((await decodeBody(response))['min_supported_play_build'], isNull);
    expect(changes.minimum, isNull);
    expect(changes.calls, hasLength(1));
  });

  test('an admin without an owner seat is 409, nothing stored', () async {
    final _Changes changes = _Changes();
    final response = await _put(changes, const {
      'build_number': 845,
      'reason': 'a bad release',
    }, seated: false);

    expect(response.statusCode, HttpStatus.conflict);
    expect((await decodeBody(response))['code'], 'admin.owner_only');
    expect(changes.calls, isEmpty);
  });

  test('a missing or non-integer number is 400, nothing stored', () async {
    for (final Object body in <Object>[
      const <String, Object?>{'reason': 'x'},
      const {'build_number': '845', 'reason': 'x'},
      const {'build_number': 845.5, 'reason': 'x'},
    ]) {
      final _Changes changes = _Changes();
      final response = await _put(changes, body);

      expect(response.statusCode, HttpStatus.badRequest, reason: '$body');
      expect((await decodeBody(response))['code'], 'app.build_number_required');
      expect(changes.calls, isEmpty);
    }
  });

  test('a number below 1 is 400, nothing stored', () async {
    final _Changes changes = _Changes();
    final response = await _put(changes, const {
      'build_number': 0,
      'reason': 'x',
    });

    expect(response.statusCode, HttpStatus.badRequest);
    expect((await decodeBody(response))['code'], 'app.play_build_invalid');
    expect(changes.calls, isEmpty);
  });

  test('a missing or non-text reason is 400, nothing stored', () async {
    for (final Object body in <Object>[
      const <String, Object?>{'build_number': 845},
      const {'build_number': 845, 'reason': null},
      const {'build_number': 845, 'reason': 7},
    ]) {
      final _Changes changes = _Changes();
      final response = await _put(changes, body);

      expect(response.statusCode, HttpStatus.badRequest, reason: '$body');
      expect((await decodeBody(response))['code'], 'app.play_reason_required');
      expect(changes.calls, isEmpty);
    }
  });

  test('a blank or over-long reason is 400, nothing stored', () async {
    for (final String reason in <String>['', '   ', 'x' * 201]) {
      final _Changes changes = _Changes();
      final response = await _put(changes, <String, Object?>{
        'build_number': 845,
        'reason': reason,
      });

      expect(response.statusCode, HttpStatus.badRequest);
      expect((await decodeBody(response))['code'], 'app.play_reason_invalid');
      expect(changes.calls, isEmpty);
    }
  });

  test('a store that cannot record answers 503, minimum unchanged', () async {
    final _Changes changes = _Changes()..fail = true;
    final response = await _put(changes, const {
      'build_number': 845,
      'reason': 'a bad release',
    });

    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect(changes.minimum, isNull);
  });

  test('a player is refused, nothing stored', () async {
    final _Changes changes = _Changes();
    final response = await _put(changes, const {
      'build_number': 845,
      'reason': 'a bad release',
    }, admin: false);

    expect(response.statusCode, HttpStatus.unauthorized);
    expect(changes.calls, isEmpty);
  });

  test('only PUT', () async {
    final response = await route.onRequest(
      wireContext(
        root: _root(_Changes(), seated: true),
        principal: adminPrincipal(),
        method: HttpMethod.get,
      ),
    );

    expect(response.statusCode, HttpStatus.methodNotAllowed);
  });
}
