import 'package:application/application.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

import '../prediction/fake_fixture_prediction_repository.dart';
import '../prediction/fake_fixture_schedule_repository.dart';
import '../scoring/fakes.dart';
import 'fakes.dart';

const _fixture1 = '77777777-7777-4777-8777-777777777777';
const _fixture2 = '88888888-8888-4888-8888-888888888888';
const _prediction1 = '99999999-9999-4999-8999-999999999999';
const _prediction2 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _participant = participantUuid;

/// Answers with [rows] and records whose scores were asked for.
final class _Reader implements MyFixtureScoreReader {
  _Reader([this.rows = const <MyFixtureScore>[], this.error]);

  final List<MyFixtureScore> rows;
  final AppError? error;
  final List<UserId> askedFor = <UserId>[];

  @override
  Future<Result<List<MyFixtureScore>>> listByUser(UserId userId) async {
    askedFor.add(userId);
    final failure = error;
    return failure == null ? Result.ok(rows) : Result.err(failure);
  }
}

void main() {
  test(
    'returns only the selected user and server-computed score data',
    () async {
      final users = InMemoryUserAdminRepository();
      final predictions = FakeFixturePredictionRepository();
      final schedules = FakeFixtureScheduleRepository();
      final results = FakeFixtureResultRepository();
      final auditLog = InMemoryAuditLogRepository();
      final audit = auditRecorderOver(auditLog);

      final target = storedUser(id: targetUuid, email: 'target@example.com');
      final other = storedUser(
        id: adminUuid,
        email: 'other@example.com',
      ).copyWith(displayName: 'Other');
      users.seed(target);
      users.seed(other);

      final participant = const ParticipantId(_participant);
      final fixture1 = const FixtureRef(_fixture1);
      final fixture2 = const FixtureRef(_fixture2);

      predictions.seedParticipantOwner(participant, target.id);
      predictions.seedPrediction(
        FixturePrediction.fromStored(
          id: const PredictionId(_prediction1),
          fixture: fixture1,
          participantId: participant,
          homeGoals: 2,
          awayGoals: 1,
          isDouble: true,
        ),
        DateTime.utc(2026, 9, 13, 10),
      );
      predictions.seedPrediction(
        FixturePrediction.fromStored(
          id: const PredictionId(_prediction2),
          fixture: fixture2,
          participantId: participant,
          homeGoals: 0,
          awayGoals: 0,
        ),
        DateTime.utc(2026, 9, 12, 10),
      );

      schedules.seed(
        FixtureSchedule.fromStored(
          fixture: fixture1,
          homeTeam: 'يوفنتوس',
          awayTeam: 'ميلان',
          kickoffAt: DateTime.utc(2026, 9, 13, 18),
          leagueName: 'الدوري الإيطالي',
        ),
      );
      schedules.seed(
        FixtureSchedule.fromStored(
          fixture: fixture2,
          homeTeam: 'روما',
          awayTeam: 'لاتسيو',
          kickoffAt: DateTime.utc(2026, 9, 12, 18),
          leagueName: 'الدوري الإيطالي',
        ),
      );
      results.seed(
        FixtureResult.fromStored(fixture: fixture1, homeGoals: 2, awayGoals: 1),
      );
      results.seed(
        FixtureResult.fromStored(fixture: fixture2, homeGoals: 1, awayGoals: 0),
      );
      final scores = _Reader([
        MyFixtureScore(
          participantId: participant,
          fixture: fixture1,
          grade: FixtureScoreGrade.exactScoreline,
          points: 6,
        ),
      ]);

      final useCase = AdminGetUserFixturePredictions(
        userAdminRepository: users,
        fixturePredictionRepository: predictions,
        fixtureScheduleRepository: schedules,
        fixtureResultRepository: results,
        myFixtureScoreReader: scores,
        auditRecorder: audit,
        clock: FakeClock(DateTime.utc(2026, 9, 14)),
      );

      final result = await useCase(
        principal: principal(userId: adminUuid),
        userId: targetUuid,
        fromUtc: DateTime.utc(2026, 9, 13),
        toUtc: DateTime.utc(2026, 9, 14),
      );

      expect(result, isA<Ok<AdminUserPredictionHistory>>());
      final history = (result as Ok<AdminUserPredictionHistory>).value;
      expect(history.user.id.value, targetUuid);
      expect(history.predictionCount, 1);
      expect(history.exactCount, 1);
      expect(history.correctDoubleCount, 1);
      expect(history.totalPoints, 6);
      expect(history.predictions, hasLength(1));
      expect(history.predictions.single.fixtureId.value, _fixture1);
      expect(history.predictions.single.points, 6);
      expect(
        history.predictions.single.grade,
        FixtureScoreGrade.exactScoreline,
      );
      expect(auditLog.rows.single.action, AuditAction.userPredictionsViewed);
      expect(auditLog.rows.single.targetRef, targetUuid);
      expect(history.sealedCount, 0);
      expect(scores.askedFor, [target.id]);
    },
  );

  test(
    'a match not yet started is counted, never shown (script 261)',
    () async {
      final users = InMemoryUserAdminRepository();
      final predictions = FakeFixturePredictionRepository();
      final schedules = FakeFixtureScheduleRepository();
      final auditLog = InMemoryAuditLogRepository();
      final target = storedUser(id: targetUuid, email: 'target@example.com');
      users.seed(target);
      const participant = ParticipantId(_participant);
      const played = FixtureRef(_fixture1);
      const upcoming = FixtureRef(_fixture2);
      final kickoff = DateTime.utc(2026, 9, 13, 18);
      predictions.seedParticipantOwner(participant, target.id);
      for (final (id, fixture, home) in [
        (_prediction1, played, 1),
        (_prediction2, upcoming, 4),
      ]) {
        predictions.seedPrediction(
          FixturePrediction.fromStored(
            id: PredictionId(id),
            fixture: fixture,
            participantId: participant,
            homeGoals: home,
            awayGoals: 0,
            isDouble: fixture == upcoming,
          ),
          DateTime.utc(2026, 9, 13, 10),
        );
      }
      schedules
        ..seed(
          FixtureSchedule.fromStored(
            fixture: played,
            homeTeam: 'روما',
            awayTeam: 'لاتسيو',
            kickoffAt: kickoff.subtract(const Duration(hours: 3)),
          ),
        )
        ..seed(
          FixtureSchedule.fromStored(
            fixture: upcoming,
            homeTeam: 'يوفنتوس',
            awayTeam: 'ميلان',
            kickoffAt: kickoff,
          ),
        );

      // Played but not scored yet, and a stray score for the sealed match.
      final reader = _Reader(const [
        MyFixtureScore(participantId: participant, fixture: played),
        MyFixtureScore(
          participantId: participant,
          fixture: upcoming,
          grade: FixtureScoreGrade.exactScoreline,
          points: 6,
        ),
      ]);

      final result =
          await AdminGetUserFixturePredictions(
            userAdminRepository: users,
            fixturePredictionRepository: predictions,
            fixtureScheduleRepository: schedules,
            fixtureResultRepository: FakeFixtureResultRepository(),
            myFixtureScoreReader: reader,
            auditRecorder: auditRecorderOver(auditLog),
            clock: FakeClock(kickoff.subtract(const Duration(minutes: 1))),
          )(
            principal: principal(userId: adminUuid),
            userId: targetUuid,
          );

      final history = (result as Ok<AdminUserPredictionHistory>).value;
      expect(history.sealedCount, 1);
      expect(history.predictionCount, 1);
      expect(history.predictions.single.fixtureId, played);
      expect(history.predictions.single.grade, FixtureScoreGrade.pending);
      expect(history.predictions.single.points, isNull);
      expect(history.totalPoints, 0);
      expect(
        history.predictions.where((row) => row.fixtureId == upcoming),
        isEmpty,
      );
    },
  );

  test('at its kickoff the match is shown', () async {
    final users = InMemoryUserAdminRepository();
    final predictions = FakeFixturePredictionRepository();
    final schedules = FakeFixtureScheduleRepository();
    final target = storedUser(id: targetUuid, email: 'target@example.com');
    users.seed(target);
    const participant = ParticipantId(_participant);
    const fixture = FixtureRef(_fixture2);
    final kickoff = DateTime.utc(2026, 9, 13, 18);
    predictions
      ..seedParticipantOwner(participant, target.id)
      ..seedPrediction(
        const FixturePrediction.fromStored(
          id: PredictionId(_prediction2),
          fixture: fixture,
          participantId: participant,
          homeGoals: 4,
          awayGoals: 0,
        ),
        DateTime.utc(2026, 9, 13, 10),
      );
    schedules.seed(
      FixtureSchedule.fromStored(
        fixture: fixture,
        homeTeam: 'يوفنتوس',
        awayTeam: 'ميلان',
        kickoffAt: kickoff,
      ),
    );

    final result =
        await AdminGetUserFixturePredictions(
          userAdminRepository: users,
          fixturePredictionRepository: predictions,
          fixtureScheduleRepository: schedules,
          fixtureResultRepository: FakeFixtureResultRepository(),
          myFixtureScoreReader: _Reader(),
          auditRecorder: auditRecorderOver(InMemoryAuditLogRepository()),
          clock: FakeClock(kickoff),
        )(
          principal: principal(userId: adminUuid),
          userId: targetUuid,
        );

    final history = (result as Ok<AdminUserPredictionHistory>).value;
    expect(history.sealedCount, 0);
    expect(history.predictions.single.predictedHomeGoals, 4);
  });

  test('a failed score read is an error, never a pending report', () async {
    final users = InMemoryUserAdminRepository();
    final predictions = FakeFixturePredictionRepository();
    final schedules = FakeFixtureScheduleRepository();
    final target = storedUser(id: targetUuid, email: 'target@example.com');
    users.seed(target);
    const participant = ParticipantId(_participant);
    const fixture = FixtureRef(_fixture1);
    final kickoff = DateTime.utc(2026, 9, 13, 18);
    predictions
      ..seedParticipantOwner(participant, target.id)
      ..seedPrediction(
        const FixturePrediction.fromStored(
          id: PredictionId(_prediction1),
          fixture: fixture,
          participantId: participant,
          homeGoals: 1,
          awayGoals: 0,
        ),
        DateTime.utc(2026, 9, 13, 10),
      );
    schedules.seed(
      FixtureSchedule.fromStored(
        fixture: fixture,
        homeTeam: 'A',
        awayTeam: 'B',
        kickoffAt: kickoff,
      ),
    );

    final result =
        await AdminGetUserFixturePredictions(
          userAdminRepository: users,
          fixturePredictionRepository: predictions,
          fixtureScheduleRepository: schedules,
          fixtureResultRepository: FakeFixtureResultRepository(),
          myFixtureScoreReader: _Reader(
            const [],
            const AppError.transient('scoring.read_failed', 'down'),
          ),
          auditRecorder: auditRecorderOver(InMemoryAuditLogRepository()),
          clock: FakeClock(kickoff),
        )(
          principal: principal(userId: adminUuid),
          userId: targetUuid,
        );

    expect(result, isA<Err<AdminUserPredictionHistory>>());
    expect(
      (result as Err<AdminUserPredictionHistory>).error.code,
      'scoring.read_failed',
    );
  });
}
