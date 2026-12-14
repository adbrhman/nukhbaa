import 'dart:math';

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

T _ok<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => fail('unexpected error: ${error.code}'),
};

String _code<T>(Result<T> result) => switch (result) {
  Ok<T>() => fail('expected an error'),
  Err<T>(:final error) => error.code,
};

List<FriendDuelTeamId> _teams(int count) => [
  for (var i = 0; i < count; i++) FriendDuelTeamId('team-$i'),
];

List<FriendDuelTeamSeat> _seats(int count, {int seed = 1}) => _ok(
  FriendDuelTeamPolicy.drawSeats(
    teams: _teams(count),
    teamCount: count,
    random: Random(seed),
  ),
);

String _pair(FriendDuelTeamPairing p) =>
    ([p.first.value, p.second.value]..sort()).join('|');

Result<FriendDuelTeam> _create(String name, {DateTime? createdAt}) =>
    FriendDuelTeam.create(
      id: const FriendDuelTeamId('team-1'),
      duelId: const FriendDuelId('duel-1'),
      leaderId: const UserId('leader-1'),
      name: name,
      createdAt: createdAt ?? DateTime.utc(2026, 12, 13),
    );

void main() {
  group('team', () {
    test('is created with a trimmed name and no seat', () {
      final team = _ok(_create('  الشعلة  '));
      expect(team.name, 'الشعلة');
      expect(team.slot, isNull);
    });

    test('refuses a bad name or a local time', () {
      expect(_code(_create('   ')), 'friend_duel.team_name_empty');
      expect(_ok(_create('ن' * 40)).name.length, 40);
      expect(_code(_create('ن' * 41)), 'friend_duel.team_name_too_long');
      expect(
        _code(_create('اليرموك', createdAt: DateTime(2026, 12, 13))),
        'friend_duel.time_not_utc',
      );
    });

    test('parses only a canonical id', () {
      const raw = '0f8fad5b-d9cb-469f-a165-70867728950e';
      expect(_ok(FriendDuelTeamId.tryParse(raw)).value, raw);
      expect(
        _code(FriendDuelTeamId.tryParse(null)),
        'gamification.friend_duel_team_id_empty',
      );
      expect(
        _code(FriendDuelTeamId.tryParse('team-1')),
        'gamification.friend_duel_team_id_malformed',
      );
    });
  });

  group('shape', () {
    test('teams are from 2 to 8', () {
      final valid = [
        for (var count = 0; count <= 12; count++)
          if (FriendDuelTeamPolicy.isValidTeamCount(count)) count,
      ];
      expect(valid, [2, 3, 4, 5, 6, 7, 8]);
      expect(_ok(FriendDuelTeamPolicy.parseTeamCount(4)), 4);
      for (final raw in [null, 0, 1, 9]) {
        expect(
          _code(FriendDuelTeamPolicy.parseTeamCount(raw)),
          'friend_duel.invalid_team_count',
        );
      }
    });

    test('a team is from 6 to 30', () {
      final valid = [
        for (var size = 0; size <= 40; size++)
          if (FriendDuelTeamPolicy.isValidTeamSize(size)) size,
      ];
      expect(valid, [for (var size = 6; size <= 30; size++) size]);
      for (final raw in [null, 4, 5, 31]) {
        expect(
          _code(FriendDuelTeamPolicy.parseTeamSize(raw)),
          'friend_duel.invalid_team_size',
        );
      }
    });

    test('counts players and rounds', () {
      expect(FriendDuelTeamPolicy.playerCount(teamCount: 4, teamSize: 6), 24);
      expect(FriendDuelTeamPolicy.roundCount(4), 3);
    });
  });

  group('draw', () {
    test('seats every team once, following the randomness', () {
      final seats = _seats(8);
      expect(seats.map((s) => s.slot), [for (var i = 0; i < 8; i++) i]);
      expect(seats.map((s) => s.teamId).toSet(), _teams(8).toSet());
      List<String> ids(int seed) => [
        for (final s in _seats(8, seed: seed)) s.teamId.value,
      ];
      expect(ids(3), ids(3));
      expect(ids(3), isNot(ids(4)));
    });

    test('refuses a missing or repeated team', () {
      Result<List<FriendDuelTeamSeat>> draw(
        List<FriendDuelTeamId> teams, {
        int count = 4,
      }) => FriendDuelTeamPolicy.drawSeats(
        teams: teams,
        teamCount: count,
        random: Random(1),
      );
      expect(_code(draw(_teams(3))), 'friend_duel.not_full');
      expect(
        _code(draw([..._teams(3), const FriendDuelTeamId('team-0')])),
        'friend_duel.duplicate_team',
      );
      expect(
        _code(draw(_teams(9), count: 9)),
        'friend_duel.invalid_team_count',
      );
    });

    test('the round order is a permutation', () {
      final turns = FriendDuelTeamPolicy.drawTurns(
        teamCount: 8,
        random: Random(2),
      );
      expect([...turns]..sort(), [1, 2, 3, 4, 5, 6, 7]);
      expect(FriendDuelTeamPolicy.drawTurns(teamCount: 2, random: Random(2)), [
        1,
      ]);
    });
  });

  group('schedule', () {
    test('an odd room has no round-robin pairings', () {
      for (final count in [3, 5, 7]) {
        final turns = FriendDuelTeamPolicy.drawTurns(
          teamCount: count,
          random: Random(2),
        );
        expect(
          _ok(
            FriendDuelTeamPolicy.schedule(seats: _seats(count), turns: turns),
          ),
          isEmpty,
        );
      }
    });

    test('every count: each pair meets once, each team once a round', () {
      for (var count = 2; count <= 8; count += 2) {
        final pairings = _ok(
          FriendDuelTeamPolicy.schedule(
            seats: _seats(count),
            turns: FriendDuelTeamPolicy.drawTurns(
              teamCount: count,
              random: Random(2),
            ),
          ),
        );
        expect(pairings.length, count * (count - 1) ~/ 2);
        expect(pairings.map(_pair).toSet().length, pairings.length);
        for (var round = 1; round <= count - 1; round++) {
          final playing = [
            for (final p in pairings)
              if (p.round == round) ...[p.first, p.second],
          ];
          expect(playing.length, count);
          expect(playing.toSet().length, count);
        }
      }
    });

    test('the rounds take the drawn turns', () {
      final seats = _seats(4);
      final plain = _ok(FriendDuelTeamPolicy.schedule(seats: seats));
      final reversed = _ok(
        FriendDuelTeamPolicy.schedule(seats: seats, turns: const [3, 2, 1]),
      );
      Set<String> roundOf(List<FriendDuelTeamPairing> all, int round) => {
        for (final p in all)
          if (p.round == round) _pair(p),
      };
      for (var round = 1; round <= 3; round++) {
        expect(roundOf(reversed, round), roundOf(plain, 4 - round));
      }
    });

    test('refuses an incomplete draw or a broken order', () {
      final seats = _seats(4);
      expect(
        _code(FriendDuelTeamPolicy.schedule(seats: seats.sublist(1))),
        'friend_duel.invalid_seats',
      );
      expect(
        _code(
          FriendDuelTeamPolicy.schedule(seats: seats, turns: const [1, 1, 2]),
        ),
        'friend_duel.invalid_turns',
      );
    });
  });
}
