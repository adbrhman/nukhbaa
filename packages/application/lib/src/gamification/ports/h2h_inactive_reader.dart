import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Why a player is in the group of the absent and the registered who never
/// predicted (NK388, decided by the owner on 2026-11-30).
enum H2hInactiveKind {
  /// He left his seat in the last group that plays for three rounds in a
  /// row without a prediction, and has not come back.
  absent('absent'),

  /// He registered a week ago or more and never made a prediction.
  neverPredicted('never_predicted');

  const H2hInactiveKind(this.wireName);

  /// The value on the wire.
  final String wireName;
}

/// One player of the group of the absent and the registered who never
/// predicted. The group plays no round: it is a count and a list.
final class H2hInactivePlayer {
  /// Creates a row.
  const H2hInactivePlayer({
    required this.userId,
    required this.displayName,
    required this.kind,
    required this.days,
  });

  /// The player.
  final UserId userId;

  /// His name, or null when he has none.
  final String? displayName;

  /// Why he is here.
  final H2hInactiveKind kind;

  /// [H2hInactiveKind.absent]: whole days since his last prediction;
  /// [H2hInactiveKind.neverPredicted]: whole days since he registered.
  final int days;
}

/// Port for the group of the absent and the registered who never
/// predicted (NK388).
///
/// Backed by `PostgresH2hInactiveReader`. Read-only: nothing is stored for
/// it; it is read from the seats left for absence and from the accounts.
///
/// General contract (Application ADR, Section 2): MUST NOT throw -- every
/// outcome is a typed [Result]; MUST map infrastructure failures to
/// [ErrorKind.transient].
abstract interface class H2hInactiveReader {
  /// The group as of [now]: the players of the latest drawn month who left
  /// their seat for absence and have not come back, then the accounts
  /// registered seven days or more before [now] with no prediction at all;
  /// neither suspended nor hidden; each kind the longest first.
  Future<Result<List<H2hInactivePlayer>>> inactiveAt(DateTime now);
}
