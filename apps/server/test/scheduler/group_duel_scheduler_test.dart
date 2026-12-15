import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:server/composition/composition_root.dart';
import 'package:server/scheduler/group_duel_scheduler.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

// NKsqd08e
const GroupId _g2 = GroupId('22222222-2222-2222-2222-222222222222');

const AppError _down = AppError.transient('db.down', 'The store is down.');

/// The run's answer, decided by the test.
final class _Settle {
  _Settle(this.answer);

  final Result<GroupDuelSettleRun> Function() answer;
  int asked = 0;

  Future<Result<GroupDuelSettleRun>> call({required DateTime now}) async {
    asked++;
    return answer();
  }
}

/// A root with only what the scheduler needs: the sweep and the error log.
CompositionRoot _root(_Settle settle, List<Map<String, Object?>> kept) =>
    CompositionRoot.forTesting(
      settleGroupDuels: settle.call,
      recordError: RecordError(errors: _KeepErrors(kept), clock: _FixedClock()),
    );

/// One fixed instant for the fingerprint.
final class _FixedClock implements Clock {
  const _FixedClock();

  @override
  DateTime nowUtc() => DateTime.utc(2026, 12, 12, 12);
}

/// The error-log port, in memory: keeps each occurrence's report as it was
/// recorded. The [RecordError] use-case does the redaction and mapping, so
/// the route stays `job group-duels`.
final class _KeepErrors implements ErrorLogRepository {
  _KeepErrors(this.kept);

  final List<Map<String, Object?>> kept;

  @override
  Future<Result<RecordedError>> record(ErrorOccurrence occurrence) async {
    kept.add(<String, Object?>{
      'route': occurrence.route,
      'error_code': occurrence.errorCode,
      'error_type': occurrence.errorType,
      'severity': occurrence.severity.name,
      'message': occurrence.message,
    });
    return Result.ok(
      RecordedError(
        groupId: kept.length,
        occurrences: kept.length,
        status: 'new',
        severity: occurrence.severity.name,
        usersAffected: 0,
        isNew: true,
        reopened: false,
      ),
    );
  }
}

void main() {
  test('a root without the job does nothing', () async {
    await lookAtGroupDuels(CompositionRoot.forTesting());
  });

  test('a clean run keeps nothing', () async {
    final settle = _Settle(
      () => const Result.ok(GroupDuelSettleRun(groups: 0, daysWritten: 0)),
    );
    final kept = <Map<String, Object?>>[];

    await lookAtGroupDuels(_root(settle, kept));

    expect(settle.asked, 1);
    expect(kept, isEmpty);
  });

  test(
    'a failed group is kept under the job; the run still succeeds',
    () async {
      final settle = _Settle(
        () => Result.ok(
          GroupDuelSettleRun(
            groups: 2,
            daysWritten: 1,
            failures: <GroupId, AppError>{_g2: _down},
          ),
        ),
      );
      final kept = <Map<String, Object?>>[];

      await lookAtGroupDuels(_root(settle, kept));

      expect(settle.asked, 1);
      expect(kept.single['route'], 'job group-duels');
      expect(kept.single['error_code'], 'db.down');
      expect(kept.single['severity'], 'high');
    },
  );

  test('a failed listing is kept under the job', () async {
    final settle = _Settle(() => const Result.err(_down));
    final kept = <Map<String, Object?>>[];

    await lookAtGroupDuels(_root(settle, kept));

    expect(kept.single['route'], 'job group-duels');
    expect(kept.single['error_code'], 'db.down');
    expect(kept.single['severity'], 'high');
  });

  test('a job that throws is kept and does not escape', () async {
    final settle = _Settle(() => throw StateError('broken'));
    final kept = <Map<String, Object?>>[];

    await lookAtGroupDuels(_root(settle, kept));

    expect(kept.single['error_type'], 'StateError');
    expect(kept.single['severity'], 'high');
  });
}
