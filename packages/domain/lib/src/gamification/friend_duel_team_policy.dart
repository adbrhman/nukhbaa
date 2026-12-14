import 'dart:math';

import 'package:domain/src/gamification/friend_duel_team.dart';
import 'package:domain/src/gamification/h2h_league_policy.dart';
import 'package:shared/shared.dart';

/// The seat a team of a room was drawn into.
final class FriendDuelTeamSeat {
  /// Creates a seat.
  const FriendDuelTeamSeat({required this.teamId, required this.slot});

  /// The seated team.
  final FriendDuelTeamId teamId;

  /// The 0-based seat of the circle.
  final int slot;
}

/// One meeting of two teams in one round of a team room.
final class FriendDuelTeamPairing {
  /// Creates a pairing.
  const FriendDuelTeamPairing({
    required this.round,
    required this.first,
    required this.second,
  });

  /// 1-based number of the round inside the room.
  final int round;

  /// The team in the lower seat.
  final FriendDuelTeamId first;

  /// The team in the higher seat.
  final FriendDuelTeamId second;
}

/// The rules of a team room's shape, draw and schedule (owner's decisions of
/// 2026-12-11 and 2026-12-13, docs/handoff/friends-duels-plan.md section 16).
///
/// Pure data and arithmetic: the caller hands in the teams and the source of
/// randomness. The room is one round-robin between TEAMS, by the circle
/// method of the head-to-head league ([H2hLeaguePolicy.opponentSlot]).
final class FriendDuelTeamPolicy {
  const FriendDuelTeamPolicy._();

  /// The fewest teams of a room.
  static const int minTeams = 2;

  /// The most teams of a room.
  static const int maxTeams = 8;

  /// The smallest team, its leader included.
  static const int minTeamSize = 6;

  /// The largest team, its leader included.
  static const int maxTeamSize = 30;

  /// Whether a room may have [count] teams: [minTeams] to [maxTeams].
  static bool isValidTeamCount(int count) =>
      count >= minTeams && count <= maxTeams;

  /// Whether a team may hold [size] players: [minTeamSize] to
  /// [maxTeamSize]. Every team of a room has the same size.
  static bool isValidTeamSize(int size) =>
      size >= minTeamSize && size <= maxTeamSize;

  /// [raw] as a number of teams.
  static Result<int> parseTeamCount(int? raw) {
    if (raw == null || !isValidTeamCount(raw)) {
      return const Result.err(_invalidTeamCount);
    }
    return Result.ok(raw);
  }

  /// [raw] as a team size.
  static Result<int> parseTeamSize(int? raw) {
    if (raw == null || !isValidTeamSize(raw)) {
      return const Result.err(
        AppError.validation(
          'friend_duel.invalid_team_size',
          'A team has from 6 to 30 players.',
        ),
      );
    }
    return Result.ok(raw);
  }

  /// Players of a full room, which is the room's stored size.
  static int playerCount({required int teamCount, required int teamSize}) =>
      teamCount * teamSize;

  /// Rounds of a room of [teamCount] teams, before the final.
  static int roundCount(int teamCount) => teamCount - 1;

  /// The draw of the seats: [teams] shuffled by [random] into the seats
  /// `0 .. teamCount - 1`. Every team of the room must be there, once each.
  /// That each team is full is the caller's check.
  static Result<List<FriendDuelTeamSeat>> drawSeats({
    required List<FriendDuelTeamId> teams,
    required int teamCount,
    required Random random,
  }) {
    if (!isValidTeamCount(teamCount)) {
      return const Result.err(_invalidTeamCount);
    }
    if (teams.length != teamCount) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_full',
          'The seats are drawn only when the room is full.',
        ),
      );
    }
    if (teams.toSet().length != teams.length) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.duplicate_team',
          'A team holds one seat of a room.',
        ),
      );
    }
    final shuffled = List<FriendDuelTeamId>.of(teams)..shuffle(random);
    return Result.ok(
      List<FriendDuelTeamSeat>.unmodifiable([
        for (var slot = 0; slot < shuffled.length; slot++)
          FriendDuelTeamSeat(teamId: shuffled[slot], slot: slot),
      ]),
    );
  }

  /// The secret order in which the rounds take the turns of the circle: a
  /// shuffle of `1 .. teamCount - 1`.
  static List<int> drawTurns({
    required int teamCount,
    required Random random,
  }) => List<int>.unmodifiable(
    <int>[for (var turn = 1; turn <= roundCount(teamCount); turn++) turn]
      ..shuffle(random),
  );

  /// Every pairing of the room, by round then by the lower seat.
  ///
  /// [turns] is the order drawn by [drawTurns]; empty, round n takes turn n.
  static Result<List<FriendDuelTeamPairing>> schedule({
    required List<FriendDuelTeamSeat> seats,
    List<int> turns = const <int>[],
  }) {
    final count = seats.length;
    final bySlot = <int, FriendDuelTeamId>{
      for (final seat in seats) seat.slot: seat.teamId,
    };
    if (!isValidTeamCount(count) ||
        bySlot.length != count ||
        bySlot.keys.any((slot) => slot < 0 || slot >= count) ||
        bySlot.values.toSet().length != count) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.invalid_seats',
          'The seats of the room are not a complete draw.',
        ),
      );
    }
    final rounds = roundCount(count);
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
    // NKtlg04cb: an odd number of teams has no round-robin; the two-leg
    // knockout gives the extra team a bye instead.
    if (count.isOdd) {
      return const Result.ok(<FriendDuelTeamPairing>[]);
    }
    final pairings = <FriendDuelTeamPairing>[];
    for (var round = 1; round <= rounds; round++) {
      final turn = H2hLeaguePolicy.turnOf(round: round, turns: turns);
      for (var slot = 0; slot < count; slot++) {
        final facing = H2hLeaguePolicy.opponentSlot(
          slot: slot,
          round: turn,
          capacity: count,
        );
        if (slot < facing) {
          pairings.add(
            FriendDuelTeamPairing(
              round: round,
              first: bySlot[slot]!,
              second: bySlot[facing]!,
            ),
          );
        }
      }
    }
    return Result.ok(List<FriendDuelTeamPairing>.unmodifiable(pairings));
  }

  static const AppError _invalidTeamCount = AppError.validation(
    'friend_duel.invalid_team_count',
    'A room has from 2 to 8 teams.',
  );
}
