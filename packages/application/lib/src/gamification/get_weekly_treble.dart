import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/weekly_treble_ports.dart';
import 'package:application/src/gamification/weekly_treble_sheet.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// The caller's own treble of one week.
final class WeeklyTrebleView {
  /// Creates the view.
  const WeeklyTrebleView({
    required this.week,
    required this.sheet,
    required this.canPick,
    required this.choosable,
  });

  /// The week.
  final WeekWindow week;

  /// The filled slots, their points and the teams they hold.
  final TrebleSheet sheet;

  /// Whether new picks are taken for this week now.
  final bool canPick;

  /// The matches a slot may still be filled with, by kickoff; empty when
  /// [canPick] is false.
  final List<TrebleFixture> choosable;
}

/// Use-case: the caller's own treble of a week. It never reads anybody else's
/// picks, and the switch decides only whether new ones are taken.
///
/// Never throws; returns a typed [Result].
final class GetWeeklyTreble {
  /// Creates the use-case over its collaborators.
  const GetWeeklyTreble({
    required TreblePickStore pickStore,
    required TrebleFixtureReader fixtureReader,
    required TrebleGate gate,
    required Clock clock,
  }) : _picks = pickStore,
       _fixtures = fixtureReader,
       _gate = gate,
       _clock = clock;

  final TreblePickStore _picks;
  final TrebleFixtureReader _fixtures;
  final TrebleGate _gate;
  final Clock _clock;

  /// [principal]'s treble of the week starting on [weekStart] (`YYYY-MM-DD`,
  /// a Monday).
  Future<Result<WeeklyTrebleView>> call({
    required AuthenticatedUser principal,
    required String weekStart,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }
    final weekResult = WeekWindow.tryParse(weekStart);
    if (weekResult is Err<WeekWindow>) {
      return Result.err(weekResult.error);
    }
    final week = (weekResult as Ok<WeekWindow>).value;
    final DateTime now = _clock.nowUtc();

    final sheetResult = await TrebleSheet.read(
      pickStore: _picks,
      fixtureReader: _fixtures,
      userId: principal.userId,
      week: week,
      now: now,
    );
    if (sheetResult is Err<TrebleSheet>) {
      return Result.err(sheetResult.error);
    }
    final sheet = (sheetResult as Ok<TrebleSheet>).value;

    final bool current =
        week == WeekWindow.containing(now) &&
        !week.monday.isBefore(WeeklyTreblePolicy.firstWeek.monday);
    final bool canPick =
        current &&
        switch (await _gate.isOpen()) {
          Ok<bool>(:final value) => value,
          Err<bool>() => false,
        };
    if (!canPick) {
      return Result.ok(
        WeeklyTrebleView(
          week: week,
          sheet: sheet,
          canPick: false,
          choosable: const <TrebleFixture>[],
        ),
      );
    }

    final fixturesResult = await _fixtures.fixturesKickingOff(
      fromAt: week.startAt,
      toAt: week.endAt,
    );
    if (fixturesResult is Err<List<TrebleFixture>>) {
      return Result.err(fixturesResult.error);
    }
    final choosable =
        (fixturesResult as Ok<List<TrebleFixture>>).value
            .where((found) => found.isPickableAt(now))
            .toList()
          ..sort((a, b) => a.match.kickoffAt.compareTo(b.match.kickoffAt));
    return Result.ok(
      WeeklyTrebleView(
        week: week,
        sheet: sheet,
        canPick: true,
        choosable: List<TrebleFixture>.unmodifiable(choosable),
      ),
    );
  }
}
