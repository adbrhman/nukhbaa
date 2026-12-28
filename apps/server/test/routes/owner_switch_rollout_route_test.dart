import 'dart:io';

import 'package:application/application.dart';
import 'package:contracts/contracts.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:server/composition/composition_root.dart';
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

/// The `friend_duels` row in memory, behind the real adapter.
final class _Table implements PostgresConnection {
  int share = 100;
  int writes = 0;
  String? reason;
  Object? by;

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    if (sql.contains('UPDATE ops.owner_switches')) {
      writes++;
      share = parameters['percent']! as int;
      reason = parameters['reason']! as String;
      by = parameters['by'];
    }
    return Result.ok([
      {
        'switch_key': 'friend_duels',
        'is_on': true,
        'rollout_percent': share,
        'reason': reason,
        'changed_by': by,
        'changed_at': DateTime.utc(2026, 12, 29),
      },
    ]);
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

// NKrdm08a
/// R08b1: `PUT /owner/switches/{key}` `{"rollout_percent", "reason"}`
/// through the real use-case and adapter.
void main() {
  late _Table table;

  Future<Response> put(
    Object body, {
    String key = 'friend_duels',
    AuthenticatedUser? principal,
  }) {
    final switches = PostgresOwnerSwitches(table);
    return switch_route.onRequest(
      wireContext(
        root: CompositionRoot.forTesting(
          ownerSwitchBoard: OwnerSwitchBoard(
            settings: switches,
            rollouts: switches,
            owners: const _Seats(),
          ),
        ),
        principal: principal ?? adminPrincipal(),
        method: HttpMethod.put,
        body: body,
      ),
      key,
    );
  }

  Future<Object?> codeOf(Future<Response> response) async =>
      (await decodeBody(await response))['code'];

  setUp(() => table = _Table());

  test('an owner narrows the rooms and the switch stays on', () async {
    final response = await put(const {
      'rollout_percent': 25,
      'reason': 'trial',
    });

    expect(response.statusCode, HttpStatus.ok);
    final line = OwnerSwitchDto.fromJson(await decodeBody(response));
    expect(line.rolloutPercent, 25);
    expect(line.isOn, isTrue);
    expect(line.reason, 'trial');
    expect(line.changedBy, OwnerSwitchDto.byYou);
  });

  test('a bad share, no reason or a mixed body writes nothing', () async {
    for (final Object? bad in <Object?>[-1, 101, '25', null]) {
      expect(
        await codeOf(put({'rollout_percent': bad, 'reason': 'x'})),
        'owner.rollout_invalid',
      );
    }
    expect(
      await codeOf(put(const {'rollout_percent': 25})),
      'owner.reason_required',
    );
    expect(
      await codeOf(
        put(const {'rollout_percent': 25, 'is_on': false, 'reason': 'x'}),
      ),
      'owner.switch_invalid',
    );
    expect(table.writes, 0);
  });

  test('a switch that is not per player takes no share', () async {
    expect(
      await codeOf(
        put(const {'rollout_percent': 25, 'reason': 'x'}, key: 'predictions'),
      ),
      'owner.rollout_unsupported',
    );
    expect(table.writes, 0);
  });

  test('an admin without a seat writes nothing', () async {
    final response = await put(
      const {'rollout_percent': 25, 'reason': 'x'},
      principal: const AuthenticatedUser(
        userId: UserId(kMemberUserId),
        role: PlatformRole.admin,
      ),
    );

    expect(response.statusCode, HttpStatus.conflict);
    expect(table.writes, 0);
  });
}
