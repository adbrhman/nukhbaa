import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:infrastructure/infrastructure.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/scheduler/friend_duel_scheduler.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

final class _FixedClock implements Clock {
  const _FixedClock();

  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 12, 12);
}

final class _MemoryErrorLog implements ErrorLogRepository {
  final List<ErrorOccurrence> kept = [];

  @override
  Future<Result<RecordedError>> record(ErrorOccurrence occurrence) async {
    kept.add(occurrence);
    return Result.ok(
      RecordedError(
        groupId: 1,
        occurrences: kept.length,
        status: 'new',
        severity: occurrence.severity.name,
        usersAffected: 0,
        isNew: kept.length == 1,
        reopened: false,
      ),
    );
  }
}

final class _Store implements FriendDuelStore {
  _Store(this.answer);

  final Result<List<FriendDuel>> Function() answer;
  int asked = 0;

  @override
  Future<Result<List<FriendDuel>>> listToAdvance() async {
    asked++;
    return answer();
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

final class _DownSheets implements FriendDuelSheetReader {
  @override
  Future<Result<FriendDuelSheet>> sheetOf(FriendDuel duel) async =>
      const Result.err(AppError.transient('db.down', 'down'));

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw StateError('unexpected: ${invocation.memberName}');
}

FriendDuel _room() {
  final created = FriendDuel.create(
    id: const FriendDuelId('33333333-3333-3333-3333-333333333333'),
    groupId: const GroupId('11111111-1111-1111-1111-111111111111'),
    creatorId: const UserId('aaaaaaaa-0000-0000-0000-000000000001'),
    name: 'Friday Duel',
    size: 10,
    createdAt: DateTime.utc(2026, 12, 1),
  );
  return (created as Ok<FriendDuel>).value;
}

/// What `ops.owner_switches` answers for one key.
final class _SwitchRow implements PostgresConnection {
  _SwitchRow(this.answer);

  final Result<List<Map<String, dynamic>>> answer;
  final List<Object?> keys = <Object?>[];

  @override
  Future<Result<List<Map<String, dynamic>>>> query(
    String sql, {
    Map<String, Object?> parameters = const {},
  }) async {
    keys.add(parameters['key']);
    return answer;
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

_SwitchRow _row({required bool on}) => _SwitchRow(
  Result.ok(<Map<String, dynamic>>[
    <String, dynamic>{'is_on': on},
  ]),
);

CompositionRoot _root(
  _Store store,
  _MemoryErrorLog log, {
  _SwitchRow? switchRow,
}) => CompositionRoot.forTesting(
  advanceFriendDuels: AdvanceFriendDuels(
    store: store,
    sheets: _DownSheets(),
    switches: PostgresOwnerSwitches(switchRow ?? _row(on: true)),
  ),
  recordError: RecordError(errors: log, clock: const _FixedClock()),
);

void main() {
  test('a root without the job does nothing', () async {
    await lookAtFriendDuels(CompositionRoot.forTesting());
  });

  test('with no room to move nothing is kept', () async {
    final store = _Store(() => const Result.ok(<FriendDuel>[]));
    final log = _MemoryErrorLog();

    await lookAtFriendDuels(_root(store, log));

    expect(store.asked, 1);
    expect(log.kept, isEmpty);
  });

  // NKfdl15b
  test('the switch off or without its row: no room is read', () async {
    final log = _MemoryErrorLog();
    final missing = _SwitchRow(const Result.ok(<Map<String, dynamic>>[]));
    for (final row in <_SwitchRow>[_row(on: false), missing]) {
      final store = _Store(() => Result.ok(<FriendDuel>[_room()]));

      await lookAtFriendDuels(_root(store, log, switchRow: row));

      expect(store.asked, 0);
      expect(row.keys, ['friend_duels']);
    }
    expect(log.kept, isEmpty);
  });

  test('a switch that cannot be read is kept under the job', () async {
    final store = _Store(() => const Result.ok(<FriendDuel>[]));
    final log = _MemoryErrorLog();
    final down = _SwitchRow(
      const Result.err(AppError.transient('db.down', 'down')),
    );

    await lookAtFriendDuels(_root(store, log, switchRow: down));

    expect(store.asked, 0);
    expect(log.kept.single.route, 'job friend-duels');
    expect(log.kept.single.errorCode, 'db.down');
  });

  test('a failed listing is kept under the job', () async {
    final store = _Store(
      () => const Result.err(AppError.transient('db.timeout', 'timed out')),
    );
    final log = _MemoryErrorLog();

    await lookAtFriendDuels(_root(store, log));

    final kept = log.kept.single;
    expect(kept.route, 'job friend-duels');
    expect(kept.errorCode, 'db.timeout');
    expect(kept.severity, ErrorSeverity.high);
  });

  test('a room that could not be moved is kept', () async {
    final store = _Store(() => Result.ok(<FriendDuel>[_room()]));
    final log = _MemoryErrorLog();

    await lookAtFriendDuels(_root(store, log));

    expect(log.kept.single.errorCode, 'db.down');
  });

  test('a job that throws is kept and does not escape', () async {
    final store = _Store(() => throw StateError('broken'));
    final log = _MemoryErrorLog();

    await lookAtFriendDuels(_root(store, log));

    expect(log.kept.single.errorType, 'StateError');
  });
}
