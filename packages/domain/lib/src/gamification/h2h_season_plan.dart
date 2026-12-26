/// The season plan of the head-to-head league (owner, 2026-12-26).
///
/// From January 2027 the groups hold twelve: المجموعة 1 to 16 play for the
/// Elite Cup of thirty-two, the groups after them play for a seat among the
/// sixteen next month. The draw of January 2027 is the first to follow it.
///
/// Pure: no clock, no database.
library;

import 'package:domain/src/gamification/h2h_league_policy.dart';
import 'package:domain/src/identity/user_id.dart';

/// The rules of the season plan.
abstract final class H2hSeasonPlan {
  /// Seats of a group from January 2027.
  static const int groupSize = 12;

  /// The groups that play for the Elite Cup.
  static const int cupGroups = 16;

  /// The seats of the cup groups.
  static const int cupSeats = cupGroups * groupSize;

  /// The first `group_index` of division 2 that is past group 16.
  static const int firstLowerIndex = cupGroups - H2hLeaguePolicy.nineGroups;

  /// The places of a group past 16 that take a cup seat next month.
  static const int promotedPlaces = 2;

  /// The players a group past 16 needs for its places to count.
  static const int minPromotionGroup = 8;

  /// The rounds a player needs to have predicted in to take a cup seat.
  static const int minPromotionRounds = 7;

  /// Whether [month] is drawn and played by the plan: January 2027 on. The
  /// January draw reads December.
  static bool appliesTo(DateTime month) => month.year >= 2027;

  /// The seats of a new group of [month].
  static int groupSizeOf(DateTime month) =>
      appliesTo(month) ? groupSize : H2hLeaguePolicy.groupCapacity;

  /// Whether the three reserves play in [month]: January 2027 alone.
  static bool reservesIn(DateTime month) =>
      month.year == 2027 && month.month == 1;

  /// The groups of a month drawn from [order] (most committed first).
  ///
  /// [guaranteed] are the players who take a cup seat whatever their place
  /// in [order]. The cup seats are dealt like a snake over the cup groups;
  /// the rest are cut twelve at a time in order, so the least committed end
  /// in the last groups.
  static List<H2hDrawGroup> draw(
    List<UserId> order, {
    Set<UserId> guaranteed = const <UserId>{},
  }) {
    final top = <UserId>{...order.where(guaranteed.contains).take(cupSeats)};
    for (final user in order) {
      if (top.length >= cupSeats) {
        break;
      }
      top.add(user);
    }
    final cup = <UserId>[
      for (final user in order)
        if (top.contains(user)) user,
    ];
    final rest = <UserId>[
      for (final user in order)
        if (!top.contains(user)) user,
    ];

    final needed = (cup.length + groupSize - 1) ~/ groupSize;
    final count = needed > cupGroups ? cupGroups : needed;
    final seats = <List<H2hDrawSeat>>[
      for (var g = 0; g < count; g++) <H2hDrawSeat>[],
    ];
    for (var k = 0; k < cup.length; k++) {
      final band = k ~/ count;
      final position = k % count;
      final group = band.isEven ? position : count - 1 - position;
      seats[group].add(H2hDrawSeat(userId: cup[k], slot: band));
    }

    const firstGroups = H2hLeaguePolicy.nineGroups;
    final groups = <H2hDrawGroup>[
      for (var g = 0; g < count; g++)
        H2hDrawGroup(
          division: g < firstGroups
              ? H2hLeaguePolicy.eliteDivision
              : H2hLeaguePolicy.extraDivision,
          groupIndex: g < firstGroups ? g : g - firstGroups,
          capacity: groupSize,
          seats: List<H2hDrawSeat>.unmodifiable(seats[g]),
        ),
    ];
    for (var start = 0; start < rest.length; start += groupSize) {
      final end = start + groupSize < rest.length
          ? start + groupSize
          : rest.length;
      groups.add(
        H2hDrawGroup(
          division: H2hLeaguePolicy.extraDivision,
          groupIndex: firstLowerIndex + start ~/ groupSize,
          capacity: groupSize,
          seats: List<H2hDrawSeat>.unmodifiable([
            for (var k = start; k < end; k++)
              H2hDrawSeat(userId: rest[k], slot: k - start),
          ]),
        ),
      );
    }
    return List<H2hDrawGroup>.unmodifiable(groups);
  }

  /// The players of one group past 16 who take a cup seat next month, from
  /// its table [placings] and the [members] it holds: the first two, each
  /// with enough rounds, in a group big enough. A place not earned is not
  /// passed down.
  static Set<UserId> promotedOf(
    List<H2hPlacing> placings, {
    required int members,
  }) {
    if (members < minPromotionGroup) {
      return const <UserId>{};
    }
    return <UserId>{
      for (final placing in placings.take(promotedPlaces))
        if (placing.standing.presentRounds >= minPromotionRounds)
          placing.standing.userId,
    };
  }
}
