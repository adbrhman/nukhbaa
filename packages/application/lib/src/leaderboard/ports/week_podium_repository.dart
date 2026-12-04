/// Read/write port for the podium of a crowned week: its second and third
/// places (migration 0231, script 415).
///
/// The adapter stores and reads; who stands on the podium is the use-case's.
/// The database triggers are only the backstop: a crowned week, never its
/// champion, a player of the week.
///
/// Like the champion's, a place is never deleted:
/// [WeekPodiumRepository.replace] archives the standing places and sets the
/// new ones in one transaction, and every read returns standing places only.
///
/// General contract: MUST NOT throw; infrastructure failures are
/// [ErrorKind.transient].
library;

import 'package:application/src/leaderboard/ports/month_podium_repository.dart'
    show PodiumPlaceToSet;
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// A standing podium place as it is read back.
final class WeekPodiumPlace {
  /// Creates the record.
  const WeekPodiumPlace({
    required this.week,
    required this.place,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.exactCount,
    required this.decidedCount,
    this.photoUpdatedAt,
    this.avatarUpdatedAt,
  });

  /// The week.
  final WeekWindow week;

  /// 2 or 3.
  final int place;

  /// The player.
  final UserId userId;

  /// The player's current display name.
  final String displayName;

  /// The week's prediction points on the final board.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Decided fixtures.
  final int decidedCount;

  /// When the celebration picture was set (UTC), or null without one.
  final DateTime? photoUpdatedAt;

  /// When the player's own profile picture was set (UTC), or null.
  final DateTime? avatarUpdatedAt;
}

/// The weeks' podium store.
abstract interface class WeekPodiumRepository {
  /// The standing podium places, newest week first, then by place; at most
  /// [limit] rows.
  Future<Result<List<WeekPodiumPlace>>> list({required int limit});

  /// The standing podium of [week], by place; empty when it is not set.
  Future<Result<List<WeekPodiumPlace>>> of(WeekWindow week);

  /// Sets the podium of [week] in one transaction: every place or none. A
  /// database refusal (the week is not crowned, a champion on it, a player
  /// who did not play the week, a place already set) is an
  /// [ErrorKind.invariant] error `week.podium_refused`.
  Future<Result<void>> set({
    required WeekWindow week,
    required List<PodiumPlaceToSet> places,
    required UserId setBy,
    required DateTime setAt,
  });

  /// Replaces the podium of [week] in one transaction: every standing place
  /// is archived (superseded at [replacedAt] by [replacedBy]), then [places]
  /// are set. A week with no standing place just gets [places]. The refusals
  /// of [set] apply, and then the archive is rolled back with them.
  Future<Result<void>> replace({
    required WeekWindow week,
    required List<PodiumPlaceToSet> places,
    required UserId replacedBy,
    required DateTime replacedAt,
  });
}
