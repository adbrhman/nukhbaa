import 'package:application/src/common/clock.dart';
import 'package:application/src/gamification/ports/weekly_treble_ports.dart';
import 'package:application/src/gamification/weekly_treble_sheet.dart';
import 'package:application/src/identity/authorization.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Use-case: confirm one slot of the current week's treble. The pick is locked
/// at once (docs/handoff/weekly-treble-plan.md).
///
/// The client names the slot, the fixture and, for a team slot, the side
/// (`home` or `away`). The week, the time and the team's identity are the
/// server's.
///
/// Never throws; returns a typed [Result].
final class ChooseTrebleSlot {
  /// Creates the use-case over its collaborators.
  const ChooseTrebleSlot({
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

  /// Confirms [fixtureId] in [slot] for [principal].
  Future<Result<TreblePick>> call({
    required AuthenticatedUser principal,
    required String slot,
    required String fixtureId,
    String? side,
  }) async {
    final auth = Authorization.requireRole(principal, PlatformRole.user);
    if (auth is Err<AuthenticatedUser>) {
      return Result.err(auth.error);
    }

    final TrebleSlot? wanted = TrebleSlot.values
        .where((value) => value.wireName == slot)
        .firstOrNull;
    if (wanted == null) {
      return const Result.err(
        AppError.validation('treble.slot_unknown', 'Unknown treble slot'),
      );
    }
    final bool sideFits = wanted == TrebleSlot.threeGoals
        ? side == null
        : side == 'home' || side == 'away';
    if (!sideFits) {
      return const Result.err(
        AppError.validation(
          'treble.side_invalid',
          'A team slot takes home or away, three goals takes neither',
        ),
      );
    }

    final refResult = FixtureRef.tryParse(fixtureId);
    if (refResult is Err<FixtureRef>) {
      return Result.err(refResult.error);
    }
    final fixture = (refResult as Ok<FixtureRef>).value;

    final DateTime now = _clock.nowUtc();
    final week = WeekWindow.containing(now);
    if (week.monday.isBefore(WeeklyTreblePolicy.firstWeek.monday)) {
      return const Result.err(
        AppError.invariant('treble.not_started', 'The treble has not started'),
      );
    }
    final bool open = switch (await _gate.isOpen()) {
      Ok<bool>(:final value) => value,
      Err<bool>() => false,
    };
    if (!open) {
      return const Result.err(
        AppError.invariant('treble.closed', 'The treble is closed'),
      );
    }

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
    final TrebleSlotView? current = sheet.slots[wanted];
    if (current != null && current.state != TrebleSlotState.reopened) {
      return const Result.err(
        AppError.invariant('treble.slot_locked', 'This slot is locked'),
      );
    }

    final weekResult = await _fixtures.fixturesKickingOff(
      fromAt: week.startAt,
      toAt: week.endAt,
    );
    if (weekResult is Err<List<TrebleFixture>>) {
      return Result.err(weekResult.error);
    }
    final TrebleFixture? target = (weekResult as Ok<List<TrebleFixture>>).value
        .where((found) => found.fixture == fixture)
        .firstOrNull;
    if (target == null) {
      return const Result.err(
        AppError.invariant(
          'treble.fixture_not_in_week',
          'This match is not in this week',
        ),
      );
    }
    final TrebleMatch match = target.match;
    if (target.isTest || match.hiddenAt != null) {
      return const Result.err(
        AppError.invariant(
          'treble.fixture_unavailable',
          'This match is not available',
        ),
      );
    }
    if (!target.isPickableAt(now)) {
      return const Result.err(
        AppError.invariant('treble.fixture_started', 'This match has started'),
      );
    }

    final pick = TreblePick(
      slot: wanted,
      fixture: fixture,
      kickoffAtPick: match.kickoffAt,
      confirmedAt: now,
      teamKey: switch (side) {
        'home' => match.homeTeamKey,
        'away' => match.awayTeamKey,
        _ => null,
      },
    );
    final Set<String> taken = sheet.heldTeams;
    if (WeeklyTreblePolicy.heldTeams(pick, match).any(taken.contains)) {
      return const Result.err(
        AppError.invariant(
          'treble.team_taken',
          'This team already fills another slot this week',
        ),
      );
    }

    final saved = await _picks.save(
      userId: principal.userId,
      week: week,
      pick: pick,
      replacing: current?.pick,
    );
    return switch (saved) {
      Ok<void>() => Result.ok(pick),
      Err<void>(:final error) => Result.err(error),
    };
  }
}
