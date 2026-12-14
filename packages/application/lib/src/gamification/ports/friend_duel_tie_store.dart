/// Port for the two-leg ties of a friend duel team room
/// (docs/handoff/two-leg-duels-plan.md; tables `gamification.friend_duel_ties`
/// and `gamification.friend_duel_tie_legs`, migration 0244).
///
/// The Postgres adapter comes with tlg05.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
library;

import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// One leg of a tie: legs 1 and 2, and 3 for the extra time.
final class FriendDuelTieLeg {
  /// Creates a leg.
  const FriendDuelTieLeg({
    required this.legNo,
    required this.roundNo,
    required this.hostTeamId,
    this.firstPoints,
    this.secondPoints,
  });

  /// 1, 2 or 3.
  final int legNo;

  /// The room round the leg is played in.
  final int roundNo;

  /// The host; null for the extra time.
  final FriendDuelTeamId? hostTeamId;

  /// The first team's points; null until the leg is settled.
  final int? firstPoints;

  /// The second team's points; null until the leg is settled.
  final int? secondPoints;

  /// Whether the result is written.
  bool get isSettled => firstPoints != null && secondPoints != null;
}

/// One tie of one stage, with its legs.
final class FriendDuelTie {
  /// Creates a tie.
  const FriendDuelTie({
    required this.id,
    required this.stage,
    required this.place,
    required this.firstTeamId,
    required this.secondTeamId,
    this.winnerTeamId,
    this.decidedBy,
    this.legs = const <FriendDuelTieLeg>[],
  });

  /// The tie's identity.
  final FriendDuelTieId id;

  /// 1-based stage of the knockout; the last one is the final.
  final int stage;

  /// 0-based place inside the stage.
  final int place;

  /// The first team.
  final FriendDuelTeamId firstTeamId;

  /// The second team; null for a bye.
  final FriendDuelTeamId? secondTeamId;

  /// Who goes through; null while the tie is open.
  final FriendDuelTeamId? winnerTeamId;

  /// Which rule decided it; null while the tie is open.
  final FriendDuelTieDecidedBy? decidedBy;

  /// The legs, by leg number; none for a bye.
  final List<FriendDuelTieLeg> legs;
}

/// Stores and reads the ties of a team room.
abstract interface class FriendDuelTieStore {
  /// Every tie of the room [duelId], by stage then place.
  Future<Result<List<FriendDuelTie>>> tiesOf(FriendDuelId duelId);

  /// Writes the drawn [ties] of one stage and their legs in one transaction
  /// that locks the room's row first; [at] (UTC) is when a bye is decided.
  ///
  /// The stage is already drawn -> `friend_duel.stage_exists`.
  Future<Result<void>> addStage({
    required FriendDuelId duelId,
    required List<FriendDuelTie> ties,
    required DateTime at,
  });

  /// Adds the extra time (leg 3, no host) of the tie [tieId], played in the
  /// room round [roundNo].
  Future<Result<void>> addExtraTime({
    required FriendDuelTieId tieId,
    required int roundNo,
  });

  /// Writes the result of one leg, once, at [at] (UTC).
  Future<Result<void>> settleLeg({
    required FriendDuelTieId tieId,
    required int legNo,
    required int firstPoints,
    required int secondPoints,
    required DateTime at,
  });

  /// Writes the winner of the tie [tieId], once, at [at] (UTC).
  Future<Result<void>> decideTie({
    required FriendDuelTieId tieId,
    required FriendDuelTeamId winner,
    required FriendDuelTieDecidedBy decidedBy,
    required DateTime at,
  });
}
