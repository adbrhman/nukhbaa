import 'package:application/src/competition/ports/fixture_schedule_repository.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Null when the kickoff window of a day's board ([fromUtc] inclusive,
/// [toUtc] exclusive) is absent or sound, the refusal otherwise
/// (`leaderboard.invalid_window`): one boundary without the other, or an end
/// that is not after the start.
///
/// The season's "today" board and a friends' group's day board (sqd07) read
/// this file, so the two select the same matches.
AppError? kickoffWindowError(DateTime? fromUtc, DateTime? toUtc) {
  if ((fromUtc == null) != (toUtc == null)) {
    return const AppError.validation(
      'leaderboard.invalid_window',
      'Both window boundaries are required',
    );
  }
  if (fromUtc != null && toUtc != null && !toUtc.isAfter(fromUtc)) {
    return const AppError.validation(
      'leaderboard.invalid_window',
      'The window must end after it starts',
    );
  }
  return null;
}

/// The [fixtures] that kick off from [fromUtc] (inclusive) to [toUtc]
/// (exclusive), in the order given. A fixture with no schedule is left out.
Future<Result<List<FixtureRef>>> fixturesInKickoffWindow({
  required FixtureScheduleRepository schedules,
  required List<FixtureRef> fixtures,
  required DateTime fromUtc,
  required DateTime toUtc,
}) async {
  if (fixtures.isEmpty) {
    return Result.ok(fixtures);
  }
  final read = await schedules.findByFixtures(fixtures);
  if (read is Err<List<FixtureSchedule>>) {
    return Result.err(read.error);
  }
  final DateTime from = fromUtc.toUtc();
  final DateTime to = toUtc.toUtc();
  final Set<String> inside = <String>{
    for (final FixtureSchedule schedule
        in (read as Ok<List<FixtureSchedule>>).value)
      if (!schedule.kickoffAt.toUtc().isBefore(from) &&
          schedule.kickoffAt.toUtc().isBefore(to))
        schedule.fixture.value,
  };
  return Result.ok(<FixtureRef>[
    for (final FixtureRef fixture in fixtures)
      if (inside.contains(fixture.value)) fixture,
  ]);
}
