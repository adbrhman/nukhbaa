import 'dart:io';

import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/http/owner_switch_stop.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// dart_frog routes have no `package:` URI (they live outside `lib/`); a
// relative import is the documented way to unit-test the handler in isolation.
// ignore: always_use_package_imports
import '../../routes/owner/switches/[key]/index.dart' as switch_route;
import 'competition_route_harness.dart';

final class _Seats implements OwnerNotices {
  const _Seats();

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

/// `ops.owner_switches` in memory, behind the real adapter.
final class _Table implements PostgresConnection {
  final Map<Object?, Map<String, dynamic>> rows =
      <Object?, Map<String, dynamic>>{};

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    final Object? key = parameters['key'];
    if (sql.contains('INSERT INTO ops.owner_switches')) {
      rows[key] = <String, dynamic>{
        'switch_key': key,
        'is_on': parameters['on'],
        'reason': parameters['reason'],
        'changed_by': parameters['by'],
        'changed_at': DateTime.utc(2026, 12, 12),
      };
    }
    if (key == null) return Result.ok(rows.values.toList());
    final Map<String, dynamic>? row = rows[key];
    return Result.ok(
      row == null ? <Map<String, dynamic>>[] : <Map<String, dynamic>>[row],
    );
  }

  @override
  Future<Result<bool>> ping() async => const Result.ok(true);

  @override
  Future<Result<T>> runInTransaction<T>(
    Future<Result<T>> Function(DbExecutor tx) action,
  ) => action(this);

  @override
  Future<void> close() async {}
}

// NKfdl15
/// fdl15: the `friend_duels` switch through the owner's route, the board,
/// the Postgres adapter and the stop the player routes will call.
void main() {
  late CompositionRoot root;

  setUp(() {
    final switches = PostgresOwnerSwitches(_Table());
    root = CompositionRoot.forTesting(
      ownerSwitches: switches,
      ownerSwitchBoard: OwnerSwitchBoard(
        settings: switches,
        owners: const _Seats(),
      ),
    );
  });

  Future<Map<String, Object?>> turn({required bool on}) async => decodeBody(
    await switch_route.onRequest(
      wireContext(
        root: root,
        principal: adminPrincipal(),
        method: HttpMethod.put,
        body: {'is_on': on, 'reason': 'x'},
      ),
      'friend_duels',
    ),
  );

  test('closed before its row exists', () async {
    final refused = await ownerSwitchStop(root, OwnerSwitch.friendDuels);

    expect(refused!.statusCode, HttpStatus.conflict);
    expect((await decodeBody(refused))['code'], 'friend_duels.paused');
  });

  test('an owner opens the rooms and closes them again', () async {
    expect((await turn(on: true))['is_on'], isTrue);
    expect(await ownerSwitchStop(root, OwnerSwitch.friendDuels), isNull);

    expect((await turn(on: false))['is_on'], isFalse);
    expect(await ownerSwitchStop(root, OwnerSwitch.friendDuels), isNotNull);
  });
}
