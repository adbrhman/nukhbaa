import 'dart:math';

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';
import 'package:test/test.dart';

List<UserId> _players(int count) => [
  for (var i = 0; i < count; i++) UserId('player-$i'),
];

T _ok<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Err<T>(:final error) => fail('unexpected error: ${error.code}'),
};

String _code<T>(Result<T> result) => switch (result) {
  Ok<T>() => fail('expected an error'),
  Err<T>(:final error) => error.code,
};

List<H2hDrawSeat> _seats(int size, {int seed = 1}) => _ok(
  FriendDuelPolicy.drawSeats(
    players: _players(size),
    size: size,
    random: Random(seed),
  ),
);

String _pair(FriendDuelPairing p) =>
    ([p.first.value, p.second.value]..sort()).join('|');

void main() {
  group('size', () {
    test('is even, from 10 to 20', () {
      final valid = [
        for (var size = 0; size <= 30; size++)
          if (FriendDuelPolicy.isValidSize(size)) size,
      ];
      expect(valid, [10, 12, 14, 16, 18, 20]);
      expect(_ok(FriendDuelPolicy.parseSize(10)), 10);
      for (final raw in [null, 8, 11, 22]) {
        expect(
          _code(FriendDuelPolicy.parseSize(raw)),
          'friend_duel.invalid_size',
        );
      }
    });
  });

  group('drawSeats', () {
    test('seats every player once', () {
      final seats = _seats(12);
      expect(seats.map((s) => s.slot), [for (var i = 0; i < 12; i++) i]);
      expect(seats.map((s) => s.userId).toSet(), _players(12).toSet());
    });

    test('follows the source of randomness', () {
      List<String> ids(int seed) => [
        for (final s in _seats(20, seed: seed)) s.userId.value,
      ];
      expect(ids(3), ids(3));
      expect(ids(3), isNot(ids(4)));
    });

    test('refuses a room that is not full or holds a player twice', () {
      Result<List<H2hDrawSeat>> draw(List<UserId> players) =>
          FriendDuelPolicy.drawSeats(
            players: players,
            size: 10,
            random: Random(1),
          );
      expect(_code(draw(_players(9))), 'friend_duel.not_full');
      expect(
        _code(draw([..._players(9), const UserId('player-0')])),
        'friend_duel.duplicate_player',
      );
    });
  });

  group('schedule', () {
    test('every size: each pair meets once, each player once a round', () {
      for (var size = 10; size <= 20; size += 2) {
        final pairings = _ok(
          FriendDuelPolicy.schedule(
            seats: _seats(size),
            turns: FriendDuelPolicy.drawTurns(size: size, random: Random(2)),
          ),
        );
        expect(pairings.length, size * (size - 1) ~/ 2);
        expect(pairings.map(_pair).toSet().length, pairings.length);
        for (var round = 1; round <= size - 1; round++) {
          final playing = [
            for (final p in pairings)
              if (p.round == round) ...[p.first, p.second],
          ];
          expect(playing.length, size);
          expect(playing.toSet().length, size);
        }
      }
    });

    test('the rounds take the drawn turns', () {
      final seats = _seats(10);
      final plain = _ok(FriendDuelPolicy.schedule(seats: seats));
      final reversed = _ok(
        FriendDuelPolicy.schedule(
          seats: seats,
          turns: const [9, 8, 7, 6, 5, 4, 3, 2, 1],
        ),
      );
      Set<String> roundOf(List<FriendDuelPairing> all, int round) => {
        for (final p in all)
          if (p.round == round) _pair(p),
      };
      for (var round = 1; round <= 9; round++) {
        expect(roundOf(reversed, round), roundOf(plain, 10 - round));
      }
    });

    test('refuses an incomplete draw or a broken order', () {
      final seats = _seats(10);
      expect(
        _code(FriendDuelPolicy.schedule(seats: seats.sublist(1))),
        'friend_duel.invalid_seats',
      );
      expect(
        _code(
          FriendDuelPolicy.schedule(
            seats: seats,
            turns: const [1, 1, 2, 3, 4, 5, 6, 7, 8],
          ),
        ),
        'friend_duel.invalid_turns',
      );
    });
  });
}
