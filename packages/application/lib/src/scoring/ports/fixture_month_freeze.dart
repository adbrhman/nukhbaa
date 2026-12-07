import 'package:domain/domain.dart';
import 'package:shared/shared.dart';

/// Reads whether a fixture belongs to a monthly contest that was crowned
/// (decision d3, sec04).
///
/// A month is crowned once, with its final figures frozen into the record
/// (migration 0077). A result changed after that moves the points and the
/// boards but not the crown, so the two would disagree; this read lets
/// `RecordFixtureResult` refuse such a change to an admin who holds no owner
/// seat.
///
/// General contract: MUST NOT throw; infrastructure failures are
/// [ErrorKind.transient].
abstract interface class FixtureMonthFreeze {
  /// `Ok(true)` when [fixture] is linked to at least one month that already
  /// has a crowned champion, `Ok(false)` when it is linked to none.
  Future<Result<bool>> isFrozen(FixtureRef fixture);
}
