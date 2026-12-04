import 'package:domain/src/competition/participant_id.dart';
import 'package:domain/src/identity/user_id.dart';
import 'package:domain/src/leaderboard/week_window.dart';
import 'package:shared/shared.dart';

/// One player's already-summed results over the fixtures of a week.
///
/// **Per player, not per participant.** A player has one participant in every
/// month (`participants_season_user_uniq`, migration 0002), so a week that
/// straddles two months holds two participants of the same player. Ranking
/// the participants would show the player twice; the store sums by player
/// and names one participant ([participantId], the latest month's) to carry
/// the display name and picture. Summing is not scoring: every point here was
/// produced by `ScoreFixture` (Axioms 2/5).
final class WeekPlayerTotals {
  const WeekPlayerTotals._({
    required this.userId,
    required this.participantId,
    required this.totalPoints,
    required this.fixturesScored,
    required this.exactCount,
    required this.decidedCount,
    required this.outcomeCount,
    required this.joinedAt,
  });

  /// Builds the totals, refusing numbers no set of fixture scores can sum to.
  static Result<WeekPlayerTotals> of({
    required UserId userId,
    required ParticipantId participantId,
    required int totalPoints,
    required int fixturesScored,
    required int exactCount,
    required int decidedCount,
    int outcomeCount = 0,
    DateTime? joinedAt,
  }) {
    if (totalPoints < 0 ||
        fixturesScored < 0 ||
        exactCount < 0 ||
        decidedCount < 0 ||
        outcomeCount < 0) {
      return const Result.err(
        AppError.invariant(
          'week_totals.negative',
          'Week totals cannot be negative',
        ),
      );
    }
    if (exactCount + outcomeCount > decidedCount ||
        decidedCount > fixturesScored) {
      return const Result.err(
        AppError.invariant(
          'week_totals.inconsistent',
          'exact + outcome <= decided <= scored must hold for week totals',
        ),
      );
    }
    return Result.ok(
      WeekPlayerTotals._(
        userId: userId,
        participantId: participantId,
        totalPoints: totalPoints,
        fixturesScored: fixturesScored,
        exactCount: exactCount,
        decidedCount: decidedCount,
        outcomeCount: outcomeCount,
        joinedAt: joinedAt?.toUtc(),
      ),
    );
  }

  /// Whose totals these are.
  final UserId userId;

  /// The participant that stands for the player on the board (the latest
  /// month's): where the display name and the picture are read.
  final ParticipantId participantId;

  /// Points summed over the week's fixtures.
  final int totalPoints;

  /// How many of the week's fixtures carry a score for the player.
  final int fixturesScored;

  /// Decided fixtures called exactly right.
  final int exactCount;

  /// Decided fixtures (pending and missed excluded).
  final int decidedCount;

  /// Decided fixtures with the right outcome but not the exact score.
  final int outcomeCount;

  /// When the player's account was opened (UTC), or null when unknown: the
  /// older account wins the last tie.
  final DateTime? joinedAt;
}

/// One line of a week's board.
final class WeekBoardEntry {
  const WeekBoardEntry._({
    required this.rank,
    required this.userId,
    required this.participantId,
    required this.displayName,
    required this.points,
    required this.fixturesScored,
    required this.exactCount,
    required this.outcomeCount,
    required this.decidedCount,
    required this.priorPoints,
    required this.joinedAt,
    required this.avatarUserId,
    required this.avatarUpdatedAt,
  });

  WeekBoardEntry _placed(int place) => WeekBoardEntry._(
    rank: place,
    userId: userId,
    participantId: participantId,
    displayName: displayName,
    points: points,
    fixturesScored: fixturesScored,
    exactCount: exactCount,
    outcomeCount: outcomeCount,
    decidedCount: decidedCount,
    priorPoints: priorPoints,
    joinedAt: joinedAt,
    avatarUserId: avatarUserId,
    avatarUpdatedAt: avatarUpdatedAt,
  );

  /// The place on the board, from 1.
  final int rank;

  /// The player.
  final UserId userId;

  /// The participant that carries the player's name and picture.
  final ParticipantId participantId;

  /// The player's display name.
  final String displayName;

  /// The week's points.
  final int points;

  /// How many of the week's fixtures were scored for the player.
  final int fixturesScored;

  /// Exact scorelines in the week.
  final int exactCount;

  /// Right outcomes (not exact) in the week.
  final int outcomeCount;

  /// Decided predictions in the week: the accuracy's denominator. It does
  /// not break a tie -- the month's board does, the week's does not.
  final int decidedCount;

  /// The points the player held over the tie-break span
  /// ([WeekWindow.tieBreakSpan]) before this week.
  final int priorPoints;

  /// When the account was opened, or null when unknown.
  final DateTime? joinedAt;

  /// The user behind the picture, carried only when one is stored.
  final UserId? avatarUserId;

  /// When that picture was last replaced (the cache-busting version).
  final DateTime? avatarUpdatedAt;

  /// Whether there is a picture to draw.
  bool get hasAvatar => avatarUserId != null && avatarUpdatedAt != null;

  /// The share of decided predictions called exactly right, or null when
  /// none was decided.
  double? get accuracy => decidedCount <= 0 ? null : exactCount / decidedCount;

  @override
  bool operator ==(Object other) =>
      other is WeekBoardEntry &&
      other.rank == rank &&
      other.userId == userId &&
      other.participantId == participantId &&
      other.displayName == displayName &&
      other.points == points &&
      other.fixturesScored == fixturesScored &&
      other.exactCount == exactCount &&
      other.outcomeCount == outcomeCount &&
      other.decidedCount == decidedCount &&
      other.priorPoints == priorPoints &&
      other.joinedAt == joinedAt &&
      other.avatarUserId == avatarUserId &&
      other.avatarUpdatedAt == avatarUpdatedAt;

  @override
  int get hashCode => Object.hash(
    rank,
    userId,
    participantId,
    displayName,
    points,
    fixturesScored,
    exactCount,
    outcomeCount,
    decidedCount,
    priorPoints,
    joinedAt,
    avatarUserId,
    avatarUpdatedAt,
  );

  @override
  String toString() =>
      'WeekBoardEntry(#$rank user: ${userId.value}, points: $points)';
}

/// A week's ranked board.
///
/// **Total order (deterministic, the same as the crowning's):**
/// 1. the week's points, descending;
/// 2. exact scorelines, descending;
/// 3. right outcomes, descending;
/// 4. the points held before the week ([WeekWindow.tieBreakSpan]),
///    descending (owner decision 2026-12-04);
/// 5. the older account first, an unknown age last;
/// 6. the user id, for a stable display order only.
///
/// The number of predictions made does not break a tie (the month's board
/// does; the week's does not). Entries share a rank only when level on steps
/// 1-5, which in practice gives every player a place of his own.
final class WeekBoard {
  const WeekBoard._({required this.window, required this.entries});

  /// Ranks [totals] for [window].
  ///
  /// [displayNames] and the two avatar maps are keyed by **participant** id
  /// value (as `ParticipantReader` returns them); [priorPoints] is keyed by
  /// **user** id value, and a player absent from it held no points before the
  /// week. A player listed twice in [totals] is an invariant breach (the
  /// store sums by player), never silently merged. An empty [totals] is an
  /// empty board: a week nobody has been scored in yet.
  static Result<WeekBoard> rank({
    required WeekWindow window,
    required List<WeekPlayerTotals> totals,
    required Map<String, String> displayNames,
    Map<String, int> priorPoints = const <String, int>{},
    Map<String, UserId> avatarUserIds = const <String, UserId>{},
    Map<String, DateTime> avatarUpdatedAt = const <String, DateTime>{},
  }) {
    final Set<String> seen = <String>{};
    for (final line in totals) {
      if (!seen.add(line.userId.value)) {
        return Result.err(
          AppError.invariant(
            'week_board.duplicate_user',
            'User ${line.userId.value} appears more than once in the week '
                'totals',
          ),
        );
      }
    }

    final List<WeekBoardEntry> ordered = <WeekBoardEntry>[
      for (final line in totals)
        WeekBoardEntry._(
          rank: 0,
          userId: line.userId,
          participantId: line.participantId,
          // A player somehow missing a resolved name still renders instead
          // of throwing (Application ADR section 2).
          displayName: displayNames[line.participantId.value] ?? '?',
          points: line.totalPoints,
          fixturesScored: line.fixturesScored,
          exactCount: line.exactCount,
          outcomeCount: line.outcomeCount,
          decidedCount: line.decidedCount,
          priorPoints: priorPoints[line.userId.value] ?? 0,
          joinedAt: line.joinedAt,
          avatarUserId: avatarUserIds[line.participantId.value],
          avatarUpdatedAt: avatarUpdatedAt[line.participantId.value],
        ),
    ]..sort(_compare);

    final List<WeekBoardEntry> ranked = <WeekBoardEntry>[];
    for (var i = 0; i < ordered.length; i++) {
      final int place = i > 0 && _level(ordered[i - 1], ordered[i])
          ? ranked[i - 1].rank
          : i + 1;
      ranked.add(ordered[i]._placed(place));
    }

    return Result.ok(
      WeekBoard._(
        window: window,
        entries: List<WeekBoardEntry>.unmodifiable(ranked),
      ),
    );
  }

  /// Whether [a] and [b] are level for the crown: the same points, exact
  /// scorelines, right outcomes and points before the week. The account's
  /// age, the board's next tie-break, is applied by the crowning itself (the
  /// terms of the contest: the oldest account wins), then the owner.
  static bool levelForCrown(WeekBoardEntry a, WeekBoardEntry b) =>
      a.points == b.points &&
      a.exactCount == b.exactCount &&
      a.outcomeCount == b.outcomeCount &&
      a.priorPoints == b.priorPoints;

  static int _compare(WeekBoardEntry a, WeekBoardEntry b) {
    final int byPoints = b.points.compareTo(a.points);
    if (byPoints != 0) {
      return byPoints;
    }
    final int byExact = b.exactCount.compareTo(a.exactCount);
    if (byExact != 0) {
      return byExact;
    }
    final int byOutcome = b.outcomeCount.compareTo(a.outcomeCount);
    if (byOutcome != 0) {
      return byOutcome;
    }
    final int byPrior = b.priorPoints.compareTo(a.priorPoints);
    if (byPrior != 0) {
      return byPrior;
    }
    final int byAge = _byJoinedAt(a.joinedAt, b.joinedAt);
    if (byAge != 0) {
      return byAge;
    }
    return a.userId.value.compareTo(b.userId.value);
  }

  /// The earlier join first; an unknown join time after every known one.
  static int _byJoinedAt(DateTime? a, DateTime? b) {
    if (a == null || b == null) {
      return a == null ? (b == null ? 0 : 1) : -1;
    }
    return a.compareTo(b);
  }

  /// Neighbours share a rank only when level on every step, the age included.
  static bool _level(WeekBoardEntry a, WeekBoardEntry b) =>
      levelForCrown(a, b) && a.joinedAt == b.joinedAt;

  /// The week these standings are for.
  final WeekWindow window;

  /// The ranked entries in display order. Always an unmodifiable list.
  final List<WeekBoardEntry> entries;

  /// How many players the board ranks.
  int get size => entries.length;

  /// Every player level for the crown with the first place ([levelForCrown]):
  /// the ones a crowning must choose among. Empty on an empty board.
  List<WeekBoardEntry> get leaders {
    if (entries.isEmpty) {
      return const <WeekBoardEntry>[];
    }
    return entries
        .takeWhile((entry) => levelForCrown(entry, entries.first))
        .toList(growable: false);
  }

  @override
  bool operator ==(Object other) {
    if (other is! WeekBoard ||
        other.window != window ||
        other.entries.length != entries.length) {
      return false;
    }
    for (var i = 0; i < entries.length; i++) {
      if (other.entries[i] != entries[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(window, Object.hashAll(entries));

  @override
  String toString() => 'WeekBoard(${window.key}, ${entries.length} entries)';
}
