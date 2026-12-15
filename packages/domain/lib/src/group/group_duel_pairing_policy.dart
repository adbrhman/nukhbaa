import 'package:domain/src/identity/user_id.dart';
import 'package:shared/shared.dart';

// NKsqd08a
/// Two members who face each other on one day.
final class GroupDuelPair {
  /// Creates a pair.
  const GroupDuelPair({required this.first, required this.second});

  /// The member listed first.
  final UserId first;

  /// The member listed second.
  final UserId second;
}

/// The pairs of one day of a duels group, and who rests.
final class GroupDuelDay {
  /// Creates a day.
  const GroupDuelDay({required this.pairs, this.resting});

  /// Who faces whom today.
  final List<GroupDuelPair> pairs;

  /// The member with no opponent today (an odd head count), or null.
  final UserId? resting;
}

/// Who faces whom each day in a `duels` group (owner's decision of
/// 2026-12-15, docs/handoff/two-leg-duels-plan.md section 6b).
///
/// Every member meets a different opponent each day until all have met all
/// (the circle method); then the cycle starts again. With an odd head count
/// one member rests each day, a different one each day.
///
/// The schedule depends only on the members and the day index, so the same
/// roster always gives the same day. The caller passes the roster frozen when
/// the cycle began; a member who joins later takes part from the next cycle,
/// because a changed roster would reshuffle the days already played.
abstract final class GroupDuelPairingPolicy {
  /// The fewest members a duels group may start with.
  static const int minMembers = 6;

  /// How many days it takes everyone to meet everyone once.
  static int daysPerCycle(int memberCount) =>
      memberCount.isEven ? memberCount - 1 : memberCount;

  /// The pairs of the day [dayIndex] (0 is the first day of the cycle; a
  /// larger index wraps into the next cycle).
  static Result<GroupDuelDay> dayOf({
    required List<UserId> members,
    required int dayIndex,
  }) {
    if (dayIndex < 0) {
      return const Result.err(
        AppError.invariant(
          'group_duel.invalid_day',
          'The day index cannot be negative.',
        ),
      );
    }
    if (members.length < minMembers) {
      return const Result.err(
        AppError.invariant(
          'group_duel.too_few_members',
          'A duels group needs at least 6 members.',
        ),
      );
    }
    if (members.toSet().length != members.length) {
      return const Result.err(
        AppError.invariant(
          'group_duel.duplicate_member',
          'A member is listed twice.',
        ),
      );
    }

    final ordered = List<UserId>.of(members)
      ..sort((a, b) => a.value.compareTo(b.value));
    final slots = <UserId?>[...ordered, if (ordered.length.isOdd) null];
    final count = slots.length;
    final ring = count - 1;
    final turn = dayIndex % ring;

    // Slot 0 stays; the others turn around it one place a day.
    UserId? at(int position) =>
        position == 0 ? slots[0] : slots[1 + (position - 1 - turn) % ring];

    final pairs = <GroupDuelPair>[];
    UserId? resting;
    for (var k = 0; k < count ~/ 2; k++) {
      final first = at(k);
      final second = at(count - 1 - k);
      if (first == null) {
        resting = second;
      } else if (second == null) {
        resting = first;
      } else {
        pairs.add(GroupDuelPair(first: first, second: second));
      }
    }
    return Result.ok(
      GroupDuelDay(
        pairs: List<GroupDuelPair>.unmodifiable(pairs),
        resting: resting,
      ),
    );
  }
}
