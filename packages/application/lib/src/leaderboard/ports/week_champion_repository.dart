/// Read/write port for the crowned champions of the weeks (migration 0231,
/// script 415).
///
/// The adapter stores and reads; every rule (who may be crowned, when, who
/// may replace a crowning) is the use-cases'. The database triggers are only
/// the backstop.
///
/// **A crowning is never deleted.** [WeekChampionRepository.replace]
/// archives the active crowning (the row stays, with when and by whom it was
/// superseded) and crowns the new champion in the same transaction. Every
/// read except [WeekChampionRepository.historyOf] returns active crownings
/// only: an archived champion is not the week's champion any more.
///
/// General contract: MUST NOT throw; infrastructure failures are
/// [ErrorKind.transient].
library;

import 'package:application/src/identity/ports/user_directory.dart';
import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Who made a crowning.
enum WeekCrownSource {
  /// The server, at the owner's seat, once the week was over. Carries no
  /// reason.
  auto,

  /// An owner: a crowning by hand, or a replacement of the server's. Carries
  /// a mandatory reason.
  owner,
}

/// One champion to crown, with the final figures frozen as they stood.
///
/// There is no prize: the weekly contest has none (decided 2026-11-09).
final class WeekChampionToCrown {
  /// Creates the row.
  const WeekChampionToCrown({
    required this.userId,
    required this.points,
    required this.exactCount,
    required this.decidedCount,
  });

  /// The champion.
  final UserId userId;

  /// The week's prediction points on the final board.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Decided fixtures (the accuracy's denominator).
  final int decidedCount;
}

/// A crowning as it is read back.
final class WeekChampion {
  /// Creates the record.
  const WeekChampion({
    required this.week,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.exactCount,
    required this.decidedCount,
    required this.source,
    required this.crownedAt,
    required this.crownedBy,
    this.reason,
    this.supersededAt,
    this.supersededBy,
    this.photoUpdatedAt,
    this.avatarUpdatedAt,
  });

  /// The week.
  final WeekWindow week;

  /// The champion.
  final UserId userId;

  /// The champion's current display name.
  final String displayName;

  /// The week's prediction points on the final board.
  final int points;

  /// Exact scorelines.
  final int exactCount;

  /// Decided fixtures.
  final int decidedCount;

  /// Who made the crowning.
  final WeekCrownSource source;

  /// The owner's reason: set for [WeekCrownSource.owner], null for
  /// [WeekCrownSource.auto].
  final String? reason;

  /// When the week was crowned (UTC).
  final DateTime crownedAt;

  /// The account that crowned (the owner's seat, also for
  /// [WeekCrownSource.auto]).
  final UserId crownedBy;

  /// When an owner replaced this crowning (UTC), or null while it stands.
  final DateTime? supersededAt;

  /// Who replaced it, or null while it stands.
  final UserId? supersededBy;

  /// When the celebration picture was set (UTC), or null without one.
  final DateTime? photoUpdatedAt;

  /// When the champion's own profile picture was set (UTC), or null without
  /// one -- the fallback when there is no celebration picture.
  final DateTime? avatarUpdatedAt;

  /// Whether this crowning stands (it was not replaced).
  bool get isActive => supersededAt == null;
}

/// The store of the weeks' champions.
abstract interface class WeekChampionRepository {
  /// The standing champion of [week], or `Ok(null)` while it has none.
  Future<Result<WeekChampion?>> activeOf(WeekWindow week);

  /// Every crowning of [week], the archived ones too, oldest first: the
  /// history an owner reads before replacing one.
  Future<Result<List<WeekChampion>>> historyOf(WeekWindow week);

  /// The standing champions, newest week first, at most [limit] rows.
  Future<Result<List<WeekChampion>>> list({required int limit});

  /// Crowns [champion] in [week] at [crownedAt] by [crownedBy], in one
  /// statement. [reason] is the owner's, required for
  /// [WeekCrownSource.owner] and absent for [WeekCrownSource.auto]. A
  /// database refusal is an error: `week.already_crowned`,
  /// `week.crown_too_early`, `week.player_not_in_week`,
  /// `week.player_on_podium` (invariant) or `week.reason_required`
  /// (validation).
  Future<Result<void>> crown({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required WeekCrownSource source,
    required UserId crownedBy,
    required DateTime crownedAt,
    String? reason,
  });

  /// Replaces the standing champion of [week] by [champion], in one
  /// transaction: the standing crowning is archived (superseded at
  /// [replacedAt] by [replacedBy]), then [champion] is crowned as
  /// [WeekCrownSource.owner] with [reason]. `week.not_crowned` (invariant)
  /// when the week has no standing champion, and nothing is written. The
  /// refusals of [crown] apply to the new crowning, and then the archive is
  /// rolled back with it.
  Future<Result<void>> replace({
    required WeekWindow week,
    required WeekChampionToCrown champion,
    required String reason,
    required UserId replacedBy,
    required DateTime replacedAt,
  });

  /// Sets or replaces the celebration picture of [user], standing as the
  /// champion or on the podium of [week]. `Ok(false)` when [user] holds no
  /// standing place that week: an archived place is final, its picture too.
  Future<Result<bool>> setPhoto({
    required WeekWindow week,
    required UserId user,
    required List<int> bytes,
    required String mime,
    required DateTime now,
  });

  /// The celebration picture of [user] in [week], from the standing place,
  /// or `Ok(null)` when there is none.
  Future<Result<StoredAvatar?>> photo({
    required WeekWindow week,
    required UserId user,
  });
}
