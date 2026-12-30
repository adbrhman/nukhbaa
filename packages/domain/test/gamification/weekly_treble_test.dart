import 'package:domain/domain.dart';
import 'package:test/test.dart';

const _fixture = FixtureRef('11111111-1111-1111-1111-111111111111');

// Wednesday 2027-02-03, 21:00 in Riyadh.
final DateTime _kickoff = DateTime.utc(2027, 2, 3, 18);
final DateTime _confirmed = DateTime.utc(2027, 2, 1, 9);

TreblePick _pick(TrebleSlot slot, {String? team, DateTime? confirmedAt}) =>
    TreblePick(
      slot: slot,
      fixture: _fixture,
      kickoffAtPick: _kickoff,
      confirmedAt: confirmedAt ?? _confirmed,
      teamKey: slot == TrebleSlot.threeGoals ? null : team ?? 'home',
    );

TrebleMatch _match({
  int? home,
  int? away,
  DateTime? kickoffAt,
  DateTime? hiddenAt,
}) => TrebleMatch(
  homeTeamKey: 'home',
  awayTeamKey: 'away',
  kickoffAt: kickoffAt ?? _kickoff,
  hiddenAt: hiddenAt,
  homeGoals: home,
  awayGoals: away,
);

TrebleSlotState _state(
  TrebleSlot slot,
  TrebleMatch match, {
  String? team,
  DateTime? now,
}) => WeeklyTreblePolicy.stateOf(
  _pick(slot, team: team),
  match,
  now ?? _confirmed,
);

void main() {
  group('slot conditions', () {
    test('the winner slot needs the picked side to win', () {
      final match = _match(home: 0, away: 1);
      expect(_state(TrebleSlot.winner, match), TrebleSlotState.miss);
      expect(
        _state(TrebleSlot.winner, match, team: 'away'),
        TrebleSlotState.hit,
      );
      expect(
        _state(TrebleSlot.winner, _match(home: 1, away: 1)),
        TrebleSlotState.miss,
      );
    });

    test('the clean sheet slot needs the picked side to concede nothing', () {
      expect(
        _state(TrebleSlot.cleanSheet, _match(home: 0, away: 0)),
        TrebleSlotState.hit,
      );
      expect(
        _state(TrebleSlot.cleanSheet, _match(home: 3, away: 1)),
        TrebleSlotState.miss,
      );
      expect(
        _state(TrebleSlot.cleanSheet, _match(home: 0, away: 2), team: 'away'),
        TrebleSlotState.hit,
      );
    });

    test('three goals counts both sides', () {
      expect(
        _state(TrebleSlot.threeGoals, _match(home: 2, away: 1)),
        TrebleSlotState.hit,
      );
      expect(
        _state(TrebleSlot.threeGoals, _match(home: 2, away: 0)),
        TrebleSlotState.miss,
      );
    });

    test('a team that is not in the match does not hit', () {
      expect(
        _state(TrebleSlot.cleanSheet, _match(home: 0, away: 0), team: 'other'),
        TrebleSlotState.miss,
      );
    });
  });

  group('reopening', () {
    test('a later Riyadh day reopens an unplayed match', () {
      // 00:00 on Thursday in Riyadh, three hours later.
      final match = _match(kickoffAt: DateTime.utc(2027, 2, 3, 21));
      expect(_state(TrebleSlot.winner, match), TrebleSlotState.reopened);
    });

    test('a later hour of the same Riyadh day stays locked', () {
      final match = _match(kickoffAt: DateTime.utc(2027, 2, 3, 20, 59));
      expect(_state(TrebleSlot.winner, match), TrebleSlotState.pending);
    });

    test('hidden before kickoff reopens', () {
      final match = _match(hiddenAt: DateTime.utc(2027, 2, 3, 12));
      expect(_state(TrebleSlot.winner, match), TrebleSlotState.reopened);
    });

    test('hidden at or after kickoff stays locked', () {
      expect(
        _state(TrebleSlot.winner, _match(hiddenAt: _kickoff)),
        TrebleSlotState.pending,
      );
    });

    test('a match with a result is judged even when hidden or moved', () {
      final match = _match(
        home: 2,
        away: 0,
        kickoffAt: DateTime.utc(2027, 2, 4, 18),
        hiddenAt: DateTime.utc(2027, 2, 3, 12),
      );
      expect(_state(TrebleSlot.winner, match), TrebleSlotState.hit);
    });

    test('a pick confirmed once the match had started never counts', () {
      final pick = _pick(
        TrebleSlot.winner,
        confirmedAt: DateTime.utc(2027, 2, 3, 17),
      );
      final match = _match(
        home: 1,
        away: 0,
        kickoffAt: DateTime.utc(2027, 2, 3, 17),
      );
      expect(
        WeeklyTreblePolicy.stateOf(pick, match, _kickoff),
        TrebleSlotState.late,
      );
    });

    test('a match played in another week never counts', () {
      // 00:00 on Monday 8 February in Riyadh.
      final match = _match(
        home: 2,
        away: 0,
        kickoffAt: DateTime.utc(2027, 2, 7, 21),
      );
      expect(_state(TrebleSlot.winner, match), TrebleSlotState.reopened);
    });

    test('the last minute of the week still counts', () {
      final match = _match(
        home: 2,
        away: 0,
        kickoffAt: DateTime.utc(2027, 2, 7, 20, 59),
      );
      expect(_state(TrebleSlot.winner, match), TrebleSlotState.hit);
    });

    test('a postponed match closes again at its new kickoff', () {
      final later = DateTime.utc(2027, 2, 4, 18);
      expect(
        _state(TrebleSlot.winner, _match(kickoffAt: later), now: later),
        TrebleSlotState.pending,
      );
    });
  });

  group('points', () {
    test('three hits are worth three points', () {
      final states = {
        for (final slot in TrebleSlot.values) slot: TrebleSlotState.hit,
      };
      expect(WeeklyTreblePolicy.pointsFor(states), 3);
    });

    test('any slot short of a hit is worth nothing', () {
      for (final state in TrebleSlotState.values) {
        if (state == TrebleSlotState.hit) continue;
        expect(
          WeeklyTreblePolicy.pointsFor({
            TrebleSlot.winner: TrebleSlotState.hit,
            TrebleSlot.cleanSheet: TrebleSlotState.hit,
            TrebleSlot.threeGoals: state,
          }),
          0,
          reason: state.name,
        );
      }
      expect(
        WeeklyTreblePolicy.pointsFor({TrebleSlot.winner: TrebleSlotState.hit}),
        0,
      );
    });
  });

  group('held teams', () {
    test('a team slot holds its team and three goals holds both', () {
      expect(WeeklyTreblePolicy.heldTeams(_pick(TrebleSlot.winner), _match()), {
        'home',
      });
      expect(
        WeeklyTreblePolicy.heldTeams(_pick(TrebleSlot.threeGoals), _match()),
        {'home', 'away'},
      );
    });

    test('a reopened slot whose team was taken stays empty', () {
      // Moved from Wednesday to Thursday, then played.
      final match = _match(
        home: 2,
        away: 0,
        kickoffAt: DateTime.utc(2027, 2, 4, 18),
      );
      final states = WeeklyTreblePolicy.statesOf([
        (pick: _pick(TrebleSlot.winner), match: match),
        (
          pick: _pick(
            TrebleSlot.cleanSheet,
            confirmedAt: DateTime.utc(2027, 2, 2),
          ),
          match: match,
        ),
      ], DateTime.utc(2027, 2, 5));
      expect(states[TrebleSlot.winner], TrebleSlotState.reopened);
      expect(states[TrebleSlot.cleanSheet], TrebleSlotState.hit);
    });
  });

  // NKtrbd1
  test('the first week opens on Monday 11 January 2027 in Riyadh', () {
    expect(WeeklyTreblePolicy.firstWeek.key, '2027-01-11');
  });
}
