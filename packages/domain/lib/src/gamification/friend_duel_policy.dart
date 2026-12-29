import 'dart:math';

import 'package:domain/src/gamification/h2h_league_policy.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

/// One meeting of two players in one round of a friend duel room.
final class FriendDuelPairing {
  /// Creates a pairing.
  const FriendDuelPairing({
    required this.round,
    required this.first,
    required this.second,
  });

  /// 1-based number of the round inside the room, not the number of the
  /// head-to-head league's round it is played on.
  final int round;

  /// The player in the lower seat.
  final UserId first;

  /// The player in the higher seat.
  final UserId second;
}

/// The rules of a friend duel room's size, draw and schedule (owner's
/// decisions of 2026-12-10, docs/handoff/friends-duels-plan.md).
///
/// Pure data and arithmetic: the caller hands in the players and the source
/// of randomness. A room is one round-robin: every player meets every other
/// once, by the circle method of the head-to-head league
/// ([H2hLeaguePolicy.opponentSlot]).
final class FriendDuelPolicy {
  const FriendDuelPolicy._();

  /// Fixtures a Riyadh day needs to be a round of the rooms (0258).
  static const int roundFixtures = 6;

  /// The smallest room.
  static const int minSize = 10;

  /// The largest room.
  static const int maxSize = 20;

  /// Whether a room may have [size] seats: even, [minSize] to [maxSize].
  static bool isValidSize(int size) =>
      size >= minSize && size <= maxSize && size.isEven;

  /// [raw] as a room size.
  static Result<int> parseSize(int? raw) {
    if (raw == null || !isValidSize(raw)) {
      return const Result.err(
        AppError.validation(
          'friend_duel.invalid_size',
          'A room has an even number of players, from 10 to 20.',
        ),
      );
    }
    return Result.ok(raw);
  }

  /// Rounds of a room of [size] seats.
  static int roundCount(int size) => size - 1;

  /// The draw of the seats: [players] shuffled by [random] into the seats
  /// `0 .. size - 1`. The room must be exactly full, each player once.
  static Result<List<H2hDrawSeat>> drawSeats({
    required List<UserId> players,
    required int size,
    required Random random,
  }) {
    if (!isValidSize(size)) {
      return const Result.err(
        AppError.validation(
          'friend_duel.invalid_size',
          'A room has an even number of players, from 10 to 20.',
        ),
      );
    }
    if (players.length != size) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_full',
          'The seats are drawn only when the room is full.',
        ),
      );
    }
    if (players.toSet().length != players.length) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.duplicate_player',
          'A player holds one seat of a room.',
        ),
      );
    }
    final shuffled = List<UserId>.of(players)..shuffle(random);
    return Result.ok(
      List<H2hDrawSeat>.unmodifiable([
        for (var slot = 0; slot < shuffled.length; slot++)
          H2hDrawSeat(userId: shuffled[slot], slot: slot),
      ]),
    );
  }

  /// The order in which the rounds take the turns of the circle: a shuffle
  /// of `1 .. size - 1`. Kept on the server, as the head-to-head league's is,
  /// so no player can work out an opponent ahead of time.
  static List<int> drawTurns({required int size, required Random random}) =>
      List<int>.unmodifiable(
        <int>[for (var turn = 1; turn <= roundCount(size); turn++) turn]
          ..shuffle(random),
      );

  /// Every pairing of the room, by round then by the lower seat.
  ///
  /// [turns] is the order drawn by [drawTurns]; empty, round n takes turn n.
  static Result<List<FriendDuelPairing>> schedule({
    required List<H2hDrawSeat> seats,
    List<int> turns = const <int>[],
  }) {
    final size = seats.length;
    final bySlot = <int, UserId>{
      for (final seat in seats) seat.slot: seat.userId,
    };
    if (!isValidSize(size) ||
        bySlot.length != size ||
        bySlot.keys.any((slot) => slot < 0 || slot >= size) ||
        bySlot.values.toSet().length != size) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.invalid_seats',
          'The seats of the room are not a complete draw.',
        ),
      );
    }
    final rounds = roundCount(size);
    if (turns.isNotEmpty &&
        (turns.length != rounds ||
            turns.toSet().length != rounds ||
            turns.any((turn) => turn < 1 || turn > rounds))) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.invalid_turns',
          'The order of the rounds does not cover the room.',
        ),
      );
    }
    final pairings = <FriendDuelPairing>[];
    for (var round = 1; round <= rounds; round++) {
      final turn = H2hLeaguePolicy.turnOf(round: round, turns: turns);
      for (var slot = 0; slot < size; slot++) {
        final facing = H2hLeaguePolicy.opponentSlot(
          slot: slot,
          round: turn,
          capacity: size,
        );
        if (slot < facing) {
          pairings.add(
            FriendDuelPairing(
              round: round,
              first: bySlot[slot]!,
              second: bySlot[facing]!,
            ),
          );
        }
      }
    }
    return Result.ok(List<FriendDuelPairing>.unmodifiable(pairings));
  }
}
