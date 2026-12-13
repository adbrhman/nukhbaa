import 'package:domain/src/gamification/friend_duel_id.dart';
import 'package:domain/src/gamification/friend_duel_policy.dart';
import 'package:domain/src/gamification/friend_duel_team_policy.dart';
import 'package:domain/src/group/group_id.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

/// The status of a friend duel room, as stored in
/// `gamification.friend_duels.status` (migration 0235).
///
/// ```
/// gathering -> awaitingApproval -> running -> finalMatch -> finished
/// ```
/// Beside it: [cancelled] (by the creator, before the owner approves) and
/// [rejected] (by the owner). A full room goes back to [gathering] when a
/// player leaves it before the owner reviews it. Suspended and deleted are
/// not statuses: they are [FriendDuel.suspendedAt] and [FriendDuel.deletedAt].
enum FriendDuelStatus {
  /// Open for the members of the group to join.
  gathering,

  /// Full; waiting for the owner of the app to approve or reject it.
  awaitingApproval,

  /// Approved and drawn; the round-robin is being played.
  running,

  /// The round-robin is over; the first two play the final.
  finalMatch,

  /// The final is over; terminal.
  finished,

  /// Cancelled by its creator before the owner approved it; terminal.
  cancelled,

  /// Rejected by the owner; terminal.
  rejected;

  /// The stable wire/storage token for this status.
  String get wireValue => switch (this) {
    FriendDuelStatus.gathering => 'gathering',
    FriendDuelStatus.awaitingApproval => 'awaiting_approval',
    FriendDuelStatus.running => 'running',
    FriendDuelStatus.finalMatch => 'final',
    FriendDuelStatus.finished => 'finished',
    FriendDuelStatus.cancelled => 'cancelled',
    FriendDuelStatus.rejected => 'rejected',
  };

  /// Whether the room is unfinished: it counts toward its creator's one
  /// unfinished room (index `friend_duels_one_open_per_creator`, 0235).
  bool get isOpen => switch (this) {
    FriendDuelStatus.gathering ||
    FriendDuelStatus.awaitingApproval ||
    FriendDuelStatus.running ||
    FriendDuelStatus.finalMatch => true,
    FriendDuelStatus.finished ||
    FriendDuelStatus.cancelled ||
    FriendDuelStatus.rejected => false,
  };

  /// Whether the owner approved the room, so its approver and approval time
  /// are set (check `friend_duels_approved_state_chk`, 0235).
  bool get isApproved => switch (this) {
    FriendDuelStatus.running ||
    FriendDuelStatus.finalMatch ||
    FriendDuelStatus.finished => true,
    FriendDuelStatus.gathering ||
    FriendDuelStatus.awaitingApproval ||
    FriendDuelStatus.cancelled ||
    FriendDuelStatus.rejected => false,
  };

  /// Whether a move from this status to [next] is allowed: the same edges as
  /// the trigger `gamification.check_friend_duel_update` (0235). A move to
  /// the same status is not a move.
  bool canTransitionTo(FriendDuelStatus next) => switch (this) {
    FriendDuelStatus.gathering =>
      next == FriendDuelStatus.awaitingApproval ||
          next == FriendDuelStatus.cancelled,
    FriendDuelStatus.awaitingApproval =>
      next == FriendDuelStatus.gathering ||
          next == FriendDuelStatus.running ||
          next == FriendDuelStatus.rejected ||
          next == FriendDuelStatus.cancelled,
    FriendDuelStatus.running => next == FriendDuelStatus.finalMatch,
    FriendDuelStatus.finalMatch => next == FriendDuelStatus.finished,
    FriendDuelStatus.finished ||
    FriendDuelStatus.cancelled ||
    FriendDuelStatus.rejected => false,
  };

  /// Parses a [FriendDuelStatus] from an untrusted [raw] token, returning a
  /// validation [AppError] when it is absent or unrecognized.
  static Result<FriendDuelStatus> tryParse(String? raw) {
    for (final value in FriendDuelStatus.values) {
      if (value.wireValue == raw) {
        return Result.ok(value);
      }
    }
    return Result.err(
      AppError.validation(
        'friend_duel.status_unknown',
        'Unknown friend duel status: ${raw ?? '<null>'}',
      ),
    );
  }
}

// NKtmd04b
/// Who meets whom in a room, as stored in `gamification.friend_duels.mode`
/// (migration 0242).
enum FriendDuelMode {
  /// The players meet one another.
  individual('individual'),

  /// Teams of one size meet one another.
  teams('teams');

  const FriendDuelMode(this.wireValue);

  /// The stable wire/storage token for this mode.
  final String wireValue;

  /// Parses a [FriendDuelMode] from an untrusted [raw] token, returning a
  /// validation [AppError] when it is absent or unrecognized.
  static Result<FriendDuelMode> tryParse(String? raw) {
    for (final value in FriendDuelMode.values) {
      if (value.wireValue == raw) {
        return Result.ok(value);
      }
    }
    return Result.err(
      AppError.validation(
        'friend_duel.mode_unknown',
        'Unknown friend duel mode: ${raw ?? '<null>'}',
      ),
    );
  }
}

/// One friend duel room: a round-robin between 10 and 20 members of one
/// group, approved by the owner of the app, then a final
/// (docs/handoff/friends-duels-plan.md; table `gamification.friend_duels`,
/// migration 0235).
///
/// The room only, not its players: who sits in it and where lives in
/// `gamification.friend_duel_members`, so the checks that need the players
/// (full to leave [FriendDuelStatus.gathering], every seat drawn to run) are
/// the use-cases' and the database's. Who may act (the creator, a member,
/// the owner) is the use-cases' too: an aggregate cannot see the caller.
///
/// Pure and immutable: every change returns a new value.
final class FriendDuel {
  const FriendDuel._({
    required this.id,
    required this.groupId,
    required this.creatorId,
    required this.name,
    required this.size,
    required this.status,
    required this.approvedBy,
    required this.approvedAt,
    required this.suspendedAt,
    required this.deletedAt,
    required this.createdAt,
    required this.mode,
    required this.teamSize,
  });

  /// Rehydrates a [FriendDuel] from already-trusted stored fields (used by
  /// the infrastructure mapper). No validation beyond typing: a new room
  /// from untrusted input goes through [create].
  const FriendDuel.fromStored({
    required this.id,
    required this.groupId,
    required this.creatorId,
    required this.name,
    required this.size,
    required this.status,
    required this.approvedBy,
    required this.approvedAt,
    required this.suspendedAt,
    required this.deletedAt,
    required this.createdAt,
    this.mode = FriendDuelMode.individual,
    this.teamSize,
  });

  /// A new room, [FriendDuelStatus.gathering], from validated inputs.
  ///
  /// [name] is trimmed and holds 1 to [maxNameLength] characters, counted
  /// as the database counts them (`char_length`, code points). [size] counts
  /// players: even, 10 to 20 in an individual room ([FriendDuelPolicy]); in
  /// a team room an even number of teams of [teamSize]
  /// ([FriendDuelTeamPolicy]). [createdAt] is UTC.
  static Result<FriendDuel> create({
    required FriendDuelId id,
    required GroupId groupId,
    required UserId creatorId,
    required String name,
    required int size,
    required DateTime createdAt,
    FriendDuelMode mode = FriendDuelMode.individual,
    int? teamSize,
  }) {
    final trimmed = name.trim();
    final nameError = _nameError(trimmed);
    if (nameError != null) {
      return Result.err(nameError);
    }
    final shapeError = _shapeError(mode, size, teamSize);
    if (shapeError != null) {
      return Result.err(shapeError);
    }
    if (!createdAt.isUtc) {
      return const Result.err(_notUtc);
    }
    return Result.ok(
      FriendDuel._(
        id: id,
        groupId: groupId,
        creatorId: creatorId,
        name: trimmed,
        size: size,
        status: FriendDuelStatus.gathering,
        approvedBy: null,
        approvedAt: null,
        suspendedAt: null,
        deletedAt: null,
        createdAt: createdAt,
        mode: mode,
        teamSize: teamSize,
      ),
    );
  }

  /// The longest room name, as a group's (check `friend_duels_name_len_chk`).
  static const int maxNameLength = 80;

  static const AppError _notUtc = AppError.validation(
    'friend_duel.time_not_utc',
    'Friend duel times must be provided in UTC',
  );

  static AppError? _nameError(String trimmed) {
    final length = trimmed.runes.length;
    if (length == 0) {
      return const AppError.validation(
        'friend_duel.name_empty',
        'Room name is required',
      );
    }
    if (length > maxNameLength) {
      return const AppError.validation(
        'friend_duel.name_too_long',
        'Room name must be at most $maxNameLength characters',
      );
    }
    return null;
  }

  static AppError? _shapeError(FriendDuelMode mode, int size, int? teamSize) {
    switch (mode) {
      case FriendDuelMode.individual:
        if (teamSize != null) {
          return const AppError.validation(
            'friend_duel.unexpected_team_size',
            'An individual room has no teams.',
          );
        }
        final seats = FriendDuelPolicy.parseSize(size);
        return seats is Err<int> ? seats.error : null;
      case FriendDuelMode.teams:
        final checked = FriendDuelTeamPolicy.parseTeamSize(teamSize);
        if (checked is Err<int>) {
          return checked.error;
        }
        final each = (checked as Ok<int>).value;
        final teams = FriendDuelTeamPolicy.parseTeamCount(
          size % each == 0 ? size ~/ each : null,
        );
        return teams is Err<int> ? teams.error : null;
    }
  }

  /// The aggregate identity.
  final FriendDuelId id;

  /// The group whose members play in the room. Never changes.
  final GroupId groupId;

  /// The member who opened the room. Never changes.
  final UserId creatorId;

  /// The display name (trimmed, 1 to [maxNameLength] characters).
  final String name;

  /// The room's players: even, 10 to 20, or teams times [teamSize]. Never
  /// changes.
  final int size;

  /// Whether players or teams meet. Never changes.
  final FriendDuelMode mode;

  /// Players per team of a team room, the leader included; null otherwise.
  final int? teamSize;

  /// Where the room is in its life.
  final FriendDuelStatus status;

  /// The owner who approved the room; set with [approvedAt], only once
  /// [FriendDuelStatus.isApproved].
  final UserId? approvedBy;

  /// When the owner approved the room (UTC). The first round is the first
  /// head-to-head round whose first kickoff comes after it.
  final DateTime? approvedAt;

  /// Set while the owner has the room suspended (UTC); null otherwise.
  final DateTime? suspendedAt;

  /// Set when the owner deleted the room (UTC): hidden, never removed.
  final DateTime? deletedAt;

  /// When the room was opened (UTC).
  final DateTime createdAt;

  /// Whether the owner has the room suspended.
  bool get isSuspended => suspendedAt != null;

  /// Whether the owner deleted the room.
  bool get isDeleted => deletedAt != null;

  /// Teams of a team room; null in an individual one.
  int? get teamCount {
    final each = teamSize;
    return each == null ? null : size ~/ each;
  }

  /// Rounds of the round-robin, before the final.
  int get roundCount {
    final teams = teamCount;
    return teams == null
        ? FriendDuelPolicy.roundCount(size)
        : FriendDuelTeamPolicy.roundCount(teams);
  }

  /// The room is full: it waits for the owner's review.
  Result<FriendDuel> markFull() => _moveTo(FriendDuelStatus.awaitingApproval);

  /// A player left the full room before the review: it gathers again.
  Result<FriendDuel> reopen() => _moveTo(FriendDuelStatus.gathering);

  /// The creator cancels the room, before the owner approves it.
  Result<FriendDuel> cancel() => _moveTo(FriendDuelStatus.cancelled);

  /// The owner rejects the full room.
  Result<FriendDuel> reject() => _moveTo(FriendDuelStatus.rejected);

  /// The owner [by] approves the full room at [at] (UTC); the seats are
  /// drawn in the same step (fdl08).
  Result<FriendDuel> approve({required UserId by, required DateTime at}) {
    if (!at.isUtc) {
      return const Result.err(_notUtc);
    }
    return _moveTo(FriendDuelStatus.running, approvedBy: by, approvedAt: at);
  }

  /// The round-robin is over: the first two play the final.
  Result<FriendDuel> startFinal() => _moveTo(FriendDuelStatus.finalMatch);

  /// The final is over.
  Result<FriendDuel> finish() => _moveTo(FriendDuelStatus.finished);

  /// The owner suspends the unfinished room at [at] (UTC). Its status stays;
  /// it does not move until it is resumed.
  Result<FriendDuel> suspend(DateTime at) {
    if (isDeleted) {
      return const Result.err(_deleted);
    }
    if (!at.isUtc) {
      return const Result.err(_notUtc);
    }
    if (isSuspended) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.already_suspended',
          'The room is already suspended.',
        ),
      );
    }
    if (!status.isOpen) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_open',
          'Only an unfinished room can be suspended.',
        ),
      );
    }
    return Result.ok(_copy(suspendedAt: at, deletedAt: null));
  }

  /// The owner resumes the suspended room.
  Result<FriendDuel> resume() {
    if (isDeleted) {
      return const Result.err(_deleted);
    }
    if (!isSuspended) {
      return const Result.err(
        AppError.invariant(
          'friend_duel.not_suspended',
          'The room is not suspended.',
        ),
      );
    }
    return Result.ok(_copy(suspendedAt: null, deletedAt: null));
  }

  /// The owner deletes the room at [at] (UTC): it is hidden, its rows stay.
  Result<FriendDuel> delete(DateTime at) {
    if (isDeleted) {
      return const Result.err(_deleted);
    }
    if (!at.isUtc) {
      return const Result.err(_notUtc);
    }
    return Result.ok(_copy(suspendedAt: suspendedAt, deletedAt: at));
  }

  static const AppError _deleted = AppError.invariant(
    'friend_duel.deleted',
    'The room was deleted.',
  );

  Result<FriendDuel> _moveTo(
    FriendDuelStatus next, {
    UserId? approvedBy,
    DateTime? approvedAt,
  }) {
    if (isDeleted) {
      return const Result.err(_deleted);
    }
    if (isSuspended) {
      return const Result.err(
        AppError.invariant('friend_duel.suspended', 'The room is suspended.'),
      );
    }
    if (!status.canTransitionTo(next)) {
      return Result.err(
        AppError.invariant(
          'friend_duel.invalid_transition',
          'A room cannot go from ${status.wireValue} to ${next.wireValue}.',
        ),
      );
    }
    return Result.ok(
      FriendDuel._(
        id: id,
        groupId: groupId,
        creatorId: creatorId,
        name: name,
        size: size,
        status: next,
        approvedBy: approvedBy ?? this.approvedBy,
        approvedAt: approvedAt ?? this.approvedAt,
        suspendedAt: suspendedAt,
        deletedAt: deletedAt,
        createdAt: createdAt,
        mode: mode,
        teamSize: teamSize,
      ),
    );
  }

  FriendDuel _copy({
    required DateTime? suspendedAt,
    required DateTime? deletedAt,
  }) => FriendDuel._(
    id: id,
    groupId: groupId,
    creatorId: creatorId,
    name: name,
    size: size,
    status: status,
    approvedBy: approvedBy,
    approvedAt: approvedAt,
    suspendedAt: suspendedAt,
    deletedAt: deletedAt,
    createdAt: createdAt,
    mode: mode,
    teamSize: teamSize,
  );

  @override
  bool operator ==(Object other) =>
      other is FriendDuel &&
      other.id == id &&
      other.groupId == groupId &&
      other.creatorId == creatorId &&
      other.name == name &&
      other.size == size &&
      other.status == status &&
      other.approvedBy == approvedBy &&
      other.approvedAt == approvedAt &&
      other.suspendedAt == suspendedAt &&
      other.deletedAt == deletedAt &&
      other.createdAt == createdAt &&
      other.mode == mode &&
      other.teamSize == teamSize;

  @override
  int get hashCode => Object.hash(
    id,
    groupId,
    creatorId,
    name,
    size,
    status,
    approvedBy,
    approvedAt,
    suspendedAt,
    deletedAt,
    createdAt,
    mode,
    teamSize,
  );

  @override
  String toString() =>
      'FriendDuel(${id.value}, "$name", ${status.wireValue}, $size seats)';
}
